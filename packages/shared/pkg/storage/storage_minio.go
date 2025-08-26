package storage

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/config"
	"github.com/aws/aws-sdk-go-v2/credentials"
	"github.com/aws/aws-sdk-go-v2/feature/s3/manager"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/aws/aws-sdk-go-v2/service/s3/types"

	"github.com/e2b-dev/infra/packages/shared/pkg/env"
)

const (
	minioOperationTimeout = 5 * time.Second
	minioWriteTimeout     = 30 * time.Second
	minioReadTimeout      = 15 * time.Second
)

type MinIOStorageProvider struct {
	client        *s3.Client
	presignClient *s3.PresignClient
	bucketName    string
}

var _ StorageProvider = (*MinIOStorageProvider)(nil)

type MinIOStorageObjectProvider struct {
	client     *s3.Client
	path       string
	bucketName string
	ctx        context.Context // nolint:containedctx // todo: fix the interface so this can be removed
}

var _ StorageObjectProvider = (*MinIOStorageObjectProvider)(nil)

func NewMinIOStorageProvider(ctx context.Context, bucketName string) (*MinIOStorageProvider, error) {
	endpoint := env.GetEnv("MINIO_ENDPOINT", "localhost:9000")
	accessKey := env.GetEnv("MINIO_ACCESS_KEY", "minioadmin")
	secretKey := env.GetEnv("MINIO_SECRET_KEY", "minioadmin")
	useSSL := env.GetEnv("MINIO_USE_SSL", "false") == "true"

	// Configure custom endpoint for MinIO
	customResolver := aws.EndpointResolverWithOptionsFunc(func(service, region string, options ...interface{}) (aws.Endpoint, error) {
		if service == s3.ServiceID {
			protocol := "http"
			if useSSL {
				protocol = "https"
			}
			return aws.Endpoint{
				URL:               fmt.Sprintf("%s://%s", protocol, endpoint),
				SigningRegion:     "us-east-1",
				HostnameImmutable: true,
			}, nil
		}
		return aws.Endpoint{}, fmt.Errorf("unknown endpoint requested")
	})

	cfg, err := config.LoadDefaultConfig(ctx,
		config.WithRegion("us-east-1"),
		config.WithEndpointResolverWithOptions(customResolver),
		config.WithCredentialsProvider(credentials.NewStaticCredentialsProvider(accessKey, secretKey, "")),
	)
	if err != nil {
		return nil, fmt.Errorf("failed to load MinIO config: %w", err)
	}

	client := s3.NewFromConfig(cfg, func(o *s3.Options) {
		o.UsePathStyle = true // MinIO requires path-style URLs
	})
	
	presignClient := s3.NewPresignClient(client)

	// Ensure bucket exists
	_, err = client.HeadBucket(ctx, &s3.HeadBucketInput{
		Bucket: aws.String(bucketName),
	})
	if err != nil {
		// Try to create the bucket if it doesn't exist
		_, createErr := client.CreateBucket(ctx, &s3.CreateBucketInput{
			Bucket: aws.String(bucketName),
		})
		if createErr != nil {
			return nil, fmt.Errorf("bucket %s does not exist and could not be created: %w", bucketName, createErr)
		}
	}

	return &MinIOStorageProvider{
		client:        client,
		presignClient: presignClient,
		bucketName:    bucketName,
	}, nil
}

func (m *MinIOStorageProvider) DeleteObjectsWithPrefix(ctx context.Context, prefix string) error {
	ctx, cancel := context.WithTimeout(ctx, minioOperationTimeout)
	defer cancel()

	list, err := m.client.ListObjectsV2(ctx, &s3.ListObjectsV2Input{Bucket: &m.bucketName, Prefix: &prefix})
	if err != nil {
		return err
	}

	objects := make([]types.ObjectIdentifier, 0, len(list.Contents))
	for _, obj := range list.Contents {
		objects = append(objects, types.ObjectIdentifier{Key: obj.Key})
	}

	// MinIO delete operation requires at least one object to delete.
	if len(objects) == 0 {
		return nil
	}

	_, err = m.client.DeleteObjects(
		ctx, &s3.DeleteObjectsInput{
			Bucket: aws.String(m.bucketName),
			Delete: &types.Delete{Objects: objects},
		},
	)

	return err
}

func (m *MinIOStorageProvider) GetDetails() string {
	endpoint := env.GetEnv("MINIO_ENDPOINT", "localhost:9000")
	return fmt.Sprintf("[MinIO Storage, endpoint: %s, bucket: %s]", endpoint, m.bucketName)
}

func (m *MinIOStorageProvider) UploadSignedURL(ctx context.Context, path string, ttl time.Duration) (string, error) {
	input := &s3.PutObjectInput{
		Bucket: aws.String(m.bucketName),
		Key:    aws.String(path),
	}
	resp, err := m.presignClient.PresignPutObject(ctx, input, func(opts *s3.PresignOptions) {
		opts.Expires = ttl
	})
	if err != nil {
		return "", fmt.Errorf("failed to presign PUT URL: %w", err)
	}
	return resp.URL, nil
}

func (m *MinIOStorageProvider) OpenObject(ctx context.Context, path string) (StorageObjectProvider, error) {
	return &MinIOStorageObjectProvider{
		ctx:        ctx,
		client:     m.client,
		path:       path,
		bucketName: m.bucketName,
	}, nil
}

// MinIOStorageObjectProvider methods

func (m *MinIOStorageObjectProvider) Write(p []byte) (n int, err error) {
	ctx, cancel := context.WithTimeout(m.ctx, minioWriteTimeout)
	defer cancel()

	uploader := manager.NewUploader(m.client)
	_, err = uploader.Upload(ctx, &s3.PutObjectInput{
		Bucket: aws.String(m.bucketName),
		Key:    aws.String(m.path),
		Body:   bytes.NewReader(p),
	})
	if err != nil {
		return 0, fmt.Errorf("failed to upload to MinIO: %w", err)
	}
	return len(p), nil
}

func (m *MinIOStorageObjectProvider) WriteTo(w io.Writer) (n int64, err error) {
	ctx, cancel := context.WithTimeout(m.ctx, minioReadTimeout)
	defer cancel()

	resp, err := m.client.GetObject(ctx, &s3.GetObjectInput{
		Bucket: aws.String(m.bucketName),
		Key:    aws.String(m.path),
	})
	if err != nil {
		var nsk *types.NoSuchKey
		if errors.As(err, &nsk) {
			return 0, ErrorObjectNotExist
		}
		return 0, fmt.Errorf("failed to get object from MinIO: %w", err)
	}
	defer resp.Body.Close()

	return io.Copy(w, resp.Body)
}

func (m *MinIOStorageObjectProvider) ReadAt(p []byte, off int64) (n int, err error) {
	ctx, cancel := context.WithTimeout(m.ctx, minioReadTimeout)
	defer cancel()

	// Use range request for partial reads
	rangeStr := fmt.Sprintf("bytes=%d-%d", off, off+int64(len(p))-1)
	resp, err := m.client.GetObject(ctx, &s3.GetObjectInput{
		Bucket: aws.String(m.bucketName),
		Key:    aws.String(m.path),
		Range:  aws.String(rangeStr),
	})
	if err != nil {
		var nsk *types.NoSuchKey
		if errors.As(err, &nsk) {
			return 0, ErrorObjectNotExist
		}
		return 0, fmt.Errorf("failed to read at offset from MinIO: %w", err)
	}
	defer resp.Body.Close()

	return io.ReadFull(resp.Body, p)
}

func (m *MinIOStorageObjectProvider) WriteFromFileSystem(path string) error {
	ctx, cancel := context.WithTimeout(m.ctx, minioWriteTimeout)
	defer cancel()

	file, err := os.Open(path)
	if err != nil {
		return fmt.Errorf("failed to open file: %w", err)
	}
	defer file.Close()

	uploader := manager.NewUploader(m.client)
	_, err = uploader.Upload(ctx, &s3.PutObjectInput{
		Bucket: aws.String(m.bucketName),
		Key:    aws.String(m.path),
		Body:   file,
	})
	if err != nil {
		return fmt.Errorf("failed to upload file to MinIO: %w", err)
	}

	return nil
}

func (m *MinIOStorageObjectProvider) Size() (int64, error) {
	ctx, cancel := context.WithTimeout(m.ctx, minioOperationTimeout)
	defer cancel()

	resp, err := m.client.HeadObject(ctx, &s3.HeadObjectInput{
		Bucket: aws.String(m.bucketName),
		Key:    aws.String(m.path),
	})
	if err != nil {
		var nsk *types.NoSuchKey
		if errors.As(err, &nsk) {
			return 0, ErrorObjectNotExist
		}
		return 0, fmt.Errorf("failed to get object size from MinIO: %w", err)
	}

	if resp.ContentLength == nil {
		return 0, fmt.Errorf("content length is nil")
	}

	return *resp.ContentLength, nil
}

func (m *MinIOStorageObjectProvider) Delete() error {
	ctx, cancel := context.WithTimeout(m.ctx, minioOperationTimeout)
	defer cancel()

	_, err := m.client.DeleteObject(ctx, &s3.DeleteObjectInput{
		Bucket: aws.String(m.bucketName),
		Key:    aws.String(m.path),
	})
	if err != nil {
		return fmt.Errorf("failed to delete object from MinIO: %w", err)
	}

	return nil
}
package storage

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/url"
	"os"
	"path/filepath"
	"time"

	"github.com/Azure/azure-sdk-for-go/sdk/azcore"
	"github.com/Azure/azure-sdk-for-go/sdk/azidentity"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/blob"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/container"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/sas"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/service"
)

type AzureBlobStorageProvider struct {
	client        *azblob.Client
	containerName string
	accountName   string
	accountKey    string
}

func NewAzureBlobStorageProvider(ctx context.Context, containerName string) (StorageProvider, error) {
	accountName := os.Getenv("AZURE_STORAGE_ACCOUNT_NAME")
	if accountName == "" {
		return nil, fmt.Errorf("AZURE_STORAGE_ACCOUNT_NAME environment variable is required")
	}

	// Try to use Managed Identity first
	credential, err := azidentity.NewDefaultAzureCredential(nil)
	if err != nil {
		// Fall back to account key
		accountKey := os.Getenv("AZURE_STORAGE_ACCOUNT_KEY")
		if accountKey == "" {
			return nil, fmt.Errorf("failed to get Azure credentials: %w", err)
		}

		serviceURL := fmt.Sprintf("https://%s.blob.core.windows.net/", accountName)
		sharedKeyCredential, err := azblob.NewSharedKeyCredential(accountName, accountKey)
		if err != nil {
			return nil, fmt.Errorf("failed to create shared key credential: %w", err)
		}

		client, err := azblob.NewClientWithSharedKeyCredential(serviceURL, sharedKeyCredential, nil)
		if err != nil {
			return nil, fmt.Errorf("failed to create Azure Blob client: %w", err)
		}

		return &AzureBlobStorageProvider{
			client:        client,
			containerName: containerName,
			accountName:   accountName,
			accountKey:    accountKey,
		}, nil
	}

	// Use Managed Identity
	serviceURL := fmt.Sprintf("https://%s.blob.core.windows.net/", accountName)
	client, err := azblob.NewClient(serviceURL, credential, nil)
	if err != nil {
		return nil, fmt.Errorf("failed to create Azure Blob client: %w", err)
	}

	return &AzureBlobStorageProvider{
		client:        client,
		containerName: containerName,
		accountName:   accountName,
	}, nil
}

func (p *AzureBlobStorageProvider) DeleteObjectsWithPrefix(ctx context.Context, prefix string) error {
	containerClient := p.client.ServiceClient().NewContainerClient(p.containerName)
	
	pager := containerClient.NewListBlobsFlatPager(&container.ListBlobsFlatOptions{
		Prefix: &prefix,
	})

	for pager.More() {
		resp, err := pager.NextPage(ctx)
		if err != nil {
			return fmt.Errorf("failed to list blobs: %w", err)
		}

		for _, blobItem := range resp.Segment.BlobItems {
			blobClient := containerClient.NewBlobClient(*blobItem.Name)
			_, err := blobClient.Delete(ctx, nil)
			if err != nil {
				return fmt.Errorf("failed to delete blob %s: %w", *blobItem.Name, err)
			}
		}
	}

	return nil
}

func (p *AzureBlobStorageProvider) UploadSignedURL(ctx context.Context, path string, ttl time.Duration) (string, error) {
	blobClient := p.client.ServiceClient().NewContainerClient(p.containerName).NewBlobClient(path)

	// Generate SAS token
	sasQueryParams, err := p.generateSASToken(path, ttl, sas.BlobPermissions{
		Read:   false,
		Create: true,
		Write:  true,
	})
	if err != nil {
		return "", fmt.Errorf("failed to generate SAS token: %w", err)
	}

	// Get the blob URL and append SAS token
	blobURL := blobClient.URL()
	sasURL := fmt.Sprintf("%s?%s", blobURL, sasQueryParams.Encode())

	return sasURL, nil
}

func (p *AzureBlobStorageProvider) OpenObject(ctx context.Context, path string) (StorageObjectProvider, error) {
	blobClient := p.client.ServiceClient().NewContainerClient(p.containerName).NewBlobClient(path)

	return &AzureBlobObject{
		client:    blobClient,
		ctx:       ctx,
		path:      path,
		container: p.containerName,
	}, nil
}

func (p *AzureBlobStorageProvider) GetDetails() string {
	return fmt.Sprintf("Azure Blob Storage: %s/%s", p.accountName, p.containerName)
}

func (p *AzureBlobStorageProvider) generateSASToken(blobName string, ttl time.Duration, permissions sas.BlobPermissions) (sas.QueryParameters, error) {
	if p.accountKey == "" {
		// For Managed Identity, we need to use User Delegation SAS
		// This is more complex and requires additional setup
		return sas.QueryParameters{}, fmt.Errorf("SAS token generation with Managed Identity not yet implemented")
	}

	// Create shared key credential
	credential, err := azblob.NewSharedKeyCredential(p.accountName, p.accountKey)
	if err != nil {
		return sas.QueryParameters{}, err
	}

	// Set expiry time
	now := time.Now().UTC()
	expiry := now.Add(ttl)

	// Create the SAS query parameters
	sasQueryParams, err := sas.BlobSignatureValues{
		Protocol:      sas.ProtocolHTTPS,
		StartTime:     now,
		ExpiryTime:    expiry,
		Permissions:   permissions.String(),
		ContainerName: p.containerName,
		BlobName:      blobName,
	}.SignWithSharedKey(credential)

	if err != nil {
		return sas.QueryParameters{}, err
	}

	return sasQueryParams, nil
}

type AzureBlobObject struct {
	client    *blob.Client
	ctx       context.Context
	path      string
	container string
	buffer    []byte
	offset    int64
}

func (o *AzureBlobObject) Write(p []byte) (n int, err error) {
	o.buffer = append(o.buffer, p...)
	return len(p), nil
}

func (o *AzureBlobObject) WriteTo(w io.Writer) (n int64, err error) {
	// Download the blob
	resp, err := o.client.DownloadStream(o.ctx, nil)
	if err != nil {
		var respErr *azcore.ResponseError
		if errors.As(err, &respErr) && respErr.StatusCode == 404 {
			return 0, ErrorObjectNotExist
		}
		return 0, fmt.Errorf("failed to download blob: %w", err)
	}
	defer resp.Body.Close()

	written, err := io.Copy(w, resp.Body)
	if err != nil {
		return written, fmt.Errorf("failed to copy blob content: %w", err)
	}

	return written, nil
}

func (o *AzureBlobObject) ReadAt(p []byte, off int64) (n int, err error) {
	length := int64(len(p))
	
	// Download the specific range
	resp, err := o.client.DownloadStream(o.ctx, &blob.DownloadStreamOptions{
		Range: blob.HTTPRange{
			Offset: off,
			Count:  length,
		},
	})
	if err != nil {
		var respErr *azcore.ResponseError
		if errors.As(err, &respErr) && respErr.StatusCode == 404 {
			return 0, ErrorObjectNotExist
		}
		return 0, fmt.Errorf("failed to download blob range: %w", err)
	}
	defer resp.Body.Close()

	return io.ReadFull(resp.Body, p)
}

func (o *AzureBlobObject) WriteFromFileSystem(path string) error {
	file, err := os.Open(path)
	if err != nil {
		return fmt.Errorf("failed to open file: %w", err)
	}
	defer file.Close()

	// Upload the file
	_, err = o.client.UploadFile(o.ctx, file, nil)
	if err != nil {
		return fmt.Errorf("failed to upload file to Azure Blob: %w", err)
	}

	return nil
}

func (o *AzureBlobObject) Size() (int64, error) {
	props, err := o.client.GetProperties(o.ctx, nil)
	if err != nil {
		var respErr *azcore.ResponseError
		if errors.As(err, &respErr) && respErr.StatusCode == 404 {
			return 0, ErrorObjectNotExist
		}
		return 0, fmt.Errorf("failed to get blob properties: %w", err)
	}

	if props.ContentLength == nil {
		return 0, fmt.Errorf("content length not available")
	}

	return *props.ContentLength, nil
}

func (o *AzureBlobObject) Delete() error {
	_, err := o.client.Delete(o.ctx, nil)
	if err != nil {
		var respErr *azcore.ResponseError
		if errors.As(err, &respErr) && respErr.StatusCode == 404 {
			// Already deleted, not an error
			return nil
		}
		return fmt.Errorf("failed to delete blob: %w", err)
	}

	return nil
}

// Flush writes any buffered data to Azure Blob Storage
func (o *AzureBlobObject) Flush() error {
	if len(o.buffer) == 0 {
		return nil
	}

	_, err := o.client.UploadBuffer(o.ctx, o.buffer, nil)
	if err != nil {
		return fmt.Errorf("failed to upload buffer to Azure Blob: %w", err)
	}

	o.buffer = nil
	return nil
}
package artifacts_registry

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"

	"github.com/google/go-containerregistry/pkg/name"
	containerregistry "github.com/google/go-containerregistry/pkg/v1"
	"github.com/google/go-containerregistry/pkg/v1/remote"
	"github.com/google/go-containerregistry/pkg/v1/remote/transport"

	"github.com/e2b-dev/infra/packages/shared/pkg/env"
)

type MinIOArtifactsRegistry struct {
	registryURL string
	username    string
	password    string
	client      *http.Client
}

var _ ArtifactsRegistry = (*MinIOArtifactsRegistry)(nil)

func NewMinIOArtifactsRegistry() (*MinIOArtifactsRegistry, error) {
	registryURL := env.GetEnv("DOCKER_REGISTRY_URL", "localhost:5000")
	username := env.GetEnv("DOCKER_REGISTRY_USERNAME", "")
	password := env.GetEnv("DOCKER_REGISTRY_PASSWORD", "")

	// Ensure registry URL doesn't have protocol
	registryURL = strings.TrimPrefix(registryURL, "http://")
	registryURL = strings.TrimPrefix(registryURL, "https://")

	client := &http.Client{
		Timeout: 30 * time.Second,
	}

	return &MinIOArtifactsRegistry{
		registryURL: registryURL,
		username:    username,
		password:    password,
		client:      client,
	}, nil
}

func (m *MinIOArtifactsRegistry) GetTag(ctx context.Context, templateId string, buildId string) (string, error) {
	return fmt.Sprintf("%s/templates/%s:%s", m.registryURL, templateId, buildId), nil
}

func (m *MinIOArtifactsRegistry) GetImage(ctx context.Context, templateId string, buildId string, platform containerregistry.Platform) (containerregistry.Image, error) {
	tag, err := m.GetTag(ctx, templateId, buildId)
	if err != nil {
		return nil, err
	}

	ref, err := name.ParseReference(tag)
	if err != nil {
		return nil, fmt.Errorf("failed to parse image reference: %w", err)
	}

	// Create auth options if credentials are provided
	var opts []remote.Option
	if m.username != "" && m.password != "" {
		auth := &transport.Basic{
			Username: m.username,
			Password: m.password,
		}
		opts = append(opts, remote.WithAuth(auth))
	}
	
	opts = append(opts, remote.WithContext(ctx))
	opts = append(opts, remote.WithPlatform(platform))

	// Try to get the image
	img, err := remote.Image(ref, opts...)
	if err != nil {
		// Check if it's a not found error
		if strings.Contains(err.Error(), "not found") || strings.Contains(err.Error(), "404") {
			return nil, ErrImageNotExists
		}
		return nil, fmt.Errorf("failed to get image: %w", err)
	}

	return img, nil
}

func (m *MinIOArtifactsRegistry) Delete(ctx context.Context, templateId string, buildId string) error {
	tag, err := m.GetTag(ctx, templateId, buildId)
	if err != nil {
		return err
	}

	ref, err := name.ParseReference(tag)
	if err != nil {
		return fmt.Errorf("failed to parse image reference: %w", err)
	}

	// Get manifest digest first
	var opts []remote.Option
	if m.username != "" && m.password != "" {
		auth := &transport.Basic{
			Username: m.username,
			Password: m.password,
		}
		opts = append(opts, remote.WithAuth(auth))
	}
	opts = append(opts, remote.WithContext(ctx))

	desc, err := remote.Get(ref, opts...)
	if err != nil {
		if strings.Contains(err.Error(), "not found") || strings.Contains(err.Error(), "404") {
			// Image doesn't exist, nothing to delete
			return nil
		}
		return fmt.Errorf("failed to get image descriptor: %w", err)
	}

	// Delete by digest
	digestRef := ref.Context().Digest(desc.Digest.String())
	err = remote.Delete(digestRef, opts...)
	if err != nil {
		return fmt.Errorf("failed to delete image: %w", err)
	}

	return nil
}

// Helper function to check if registry is accessible
func (m *MinIOArtifactsRegistry) CheckHealth(ctx context.Context) error {
	url := fmt.Sprintf("http://%s/v2/", m.registryURL)
	
	req, err := http.NewRequestWithContext(ctx, "GET", url, nil)
	if err != nil {
		return err
	}

	if m.username != "" && m.password != "" {
		req.SetBasicAuth(m.username, m.password)
	}

	resp, err := m.client.Do(req)
	if err != nil {
		return fmt.Errorf("registry health check failed: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(resp.Body)
		return fmt.Errorf("registry health check returned status %d: %s", resp.StatusCode, string(body))
	}

	return nil
}

// Helper function to list repositories
func (m *MinIOArtifactsRegistry) ListRepositories(ctx context.Context) ([]string, error) {
	url := fmt.Sprintf("http://%s/v2/_catalog", m.registryURL)
	
	req, err := http.NewRequestWithContext(ctx, "GET", url, nil)
	if err != nil {
		return nil, err
	}

	if m.username != "" && m.password != "" {
		req.SetBasicAuth(m.username, m.password)
	}

	resp, err := m.client.Do(req)
	if err != nil {
		return nil, fmt.Errorf("failed to list repositories: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(resp.Body)
		return nil, fmt.Errorf("failed to list repositories, status %d: %s", resp.StatusCode, string(body))
	}

	var catalog struct {
		Repositories []string `json:"repositories"`
	}

	if err := json.NewDecoder(resp.Body).Decode(&catalog); err != nil {
		return nil, fmt.Errorf("failed to decode catalog response: %w", err)
	}

	return catalog.Repositories, nil
}
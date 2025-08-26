package secrets

import (
	"context"
	"encoding/base64"
	"fmt"
	"os"
	"path/filepath"

	corev1 "k8s.io/api/core/v1"
	"k8s.io/apimachinery/pkg/api/errors"
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
	"k8s.io/client-go/kubernetes"
	"k8s.io/client-go/rest"
	"k8s.io/client-go/tools/clientcmd"

	"github.com/e2b-dev/infra/packages/shared/pkg/env"
)

// KubernetesSecretProvider provides secret management using Kubernetes Secrets
type KubernetesSecretProvider struct {
	client    *kubernetes.Clientset
	namespace string
}

// NewKubernetesSecretProvider creates a new Kubernetes secret provider
func NewKubernetesSecretProvider() (*KubernetesSecretProvider, error) {
	namespace := env.GetEnv("K8S_NAMESPACE", "e2b-system")
	
	config, err := getK8sConfig()
	if err != nil {
		return nil, fmt.Errorf("failed to get kubernetes config: %w", err)
	}

	clientset, err := kubernetes.NewForConfig(config)
	if err != nil {
		return nil, fmt.Errorf("failed to create kubernetes client: %w", err)
	}

	return &KubernetesSecretProvider{
		client:    clientset,
		namespace: namespace,
	}, nil
}

// GetSecret retrieves a secret value from Kubernetes
func (k *KubernetesSecretProvider) GetSecret(ctx context.Context, name string) (string, error) {
	// Convert secret name to Kubernetes-compatible format (lowercase, replace underscores)
	k8sSecretName := toK8sName(name)
	
	secret, err := k.client.CoreV1().Secrets(k.namespace).Get(ctx, k8sSecretName, metav1.GetOptions{})
	if err != nil {
		if errors.IsNotFound(err) {
			return "", fmt.Errorf("secret %s not found", name)
		}
		return "", fmt.Errorf("failed to get secret %s: %w", name, err)
	}

	// Look for the value in the secret data
	// Try both "value" and "data" keys, common conventions
	if val, ok := secret.Data["value"]; ok {
		return string(val), nil
	}
	if val, ok := secret.Data["data"]; ok {
		return string(val), nil
	}
	
	// If not found, try the original name as key
	if val, ok := secret.Data[name]; ok {
		return string(val), nil
	}

	return "", fmt.Errorf("secret %s exists but no value found", name)
}

// GetSecretVersion retrieves a specific version of a secret (K8s doesn't have versions, so we just get the current)
func (k *KubernetesSecretProvider) GetSecretVersion(ctx context.Context, name string, version string) (string, error) {
	// Kubernetes doesn't support secret versioning natively
	// For compatibility, we ignore the version parameter
	return k.GetSecret(ctx, name)
}

// CreateSecret creates a new secret in Kubernetes
func (k *KubernetesSecretProvider) CreateSecret(ctx context.Context, name string, value string) error {
	k8sSecretName := toK8sName(name)
	
	secret := &corev1.Secret{
		ObjectMeta: metav1.ObjectMeta{
			Name:      k8sSecretName,
			Namespace: k.namespace,
			Labels: map[string]string{
				"app":        "e2b",
				"managed-by": "e2b-infra",
			},
		},
		Type: corev1.SecretTypeOpaque,
		Data: map[string][]byte{
			"value": []byte(value),
		},
	}

	_, err := k.client.CoreV1().Secrets(k.namespace).Create(ctx, secret, metav1.CreateOptions{})
	if err != nil {
		if errors.IsAlreadyExists(err) {
			// Update existing secret
			return k.UpdateSecret(ctx, name, value)
		}
		return fmt.Errorf("failed to create secret %s: %w", name, err)
	}

	return nil
}

// UpdateSecret updates an existing secret
func (k *KubernetesSecretProvider) UpdateSecret(ctx context.Context, name string, value string) error {
	k8sSecretName := toK8sName(name)
	
	secret, err := k.client.CoreV1().Secrets(k.namespace).Get(ctx, k8sSecretName, metav1.GetOptions{})
	if err != nil {
		if errors.IsNotFound(err) {
			// Create if doesn't exist
			return k.CreateSecret(ctx, name, value)
		}
		return fmt.Errorf("failed to get secret %s: %w", name, err)
	}

	secret.Data["value"] = []byte(value)
	
	_, err = k.client.CoreV1().Secrets(k.namespace).Update(ctx, secret, metav1.UpdateOptions{})
	if err != nil {
		return fmt.Errorf("failed to update secret %s: %w", name, err)
	}

	return nil
}

// DeleteSecret deletes a secret from Kubernetes
func (k *KubernetesSecretProvider) DeleteSecret(ctx context.Context, name string) error {
	k8sSecretName := toK8sName(name)
	
	err := k.client.CoreV1().Secrets(k.namespace).Delete(ctx, k8sSecretName, metav1.DeleteOptions{})
	if err != nil && !errors.IsNotFound(err) {
		return fmt.Errorf("failed to delete secret %s: %w", name, err)
	}

	return nil
}

// ListSecrets lists all secrets in the namespace
func (k *KubernetesSecretProvider) ListSecrets(ctx context.Context) ([]string, error) {
	secretList, err := k.client.CoreV1().Secrets(k.namespace).List(ctx, metav1.ListOptions{
		LabelSelector: "app=e2b",
	})
	if err != nil {
		return nil, fmt.Errorf("failed to list secrets: %w", err)
	}

	var names []string
	for _, secret := range secretList.Items {
		names = append(names, secret.Name)
	}

	return names, nil
}

// CreateSecretFromFile creates a secret from a file
func (k *KubernetesSecretProvider) CreateSecretFromFile(ctx context.Context, name string, filePath string) error {
	data, err := os.ReadFile(filePath)
	if err != nil {
		return fmt.Errorf("failed to read file %s: %w", filePath, err)
	}

	// Base64 encode if it's likely binary data
	value := string(data)
	if !isText(data) {
		value = base64.StdEncoding.EncodeToString(data)
	}

	return k.CreateSecret(ctx, name, value)
}

// GetSecretAsFile retrieves a secret and writes it to a file
func (k *KubernetesSecretProvider) GetSecretAsFile(ctx context.Context, name string, filePath string) error {
	value, err := k.GetSecret(ctx, name)
	if err != nil {
		return err
	}

	// Try to decode if it's base64
	data := []byte(value)
	if decoded, err := base64.StdEncoding.DecodeString(value); err == nil {
		data = decoded
	}

	// Create directory if it doesn't exist
	dir := filepath.Dir(filePath)
	if err := os.MkdirAll(dir, 0755); err != nil {
		return fmt.Errorf("failed to create directory %s: %w", dir, err)
	}

	if err := os.WriteFile(filePath, data, 0600); err != nil {
		return fmt.Errorf("failed to write file %s: %w", filePath, err)
	}

	return nil
}

// Helper functions

func getK8sConfig() (*rest.Config, error) {
	// Try in-cluster config first
	config, err := rest.InClusterConfig()
	if err == nil {
		return config, nil
	}

	// Fall back to kubeconfig
	kubeconfig := os.Getenv("KUBECONFIG")
	if kubeconfig == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return nil, err
		}
		kubeconfig = filepath.Join(home, ".kube", "config")
	}

	config, err = clientcmd.BuildConfigFromFlags("", kubeconfig)
	if err != nil {
		return nil, err
	}

	return config, nil
}

// toK8sName converts a name to Kubernetes-compatible format
func toK8sName(name string) string {
	// Kubernetes names must be lowercase and can contain '-' but not '_'
	result := ""
	for i, c := range name {
		if c >= 'A' && c <= 'Z' {
			if i > 0 {
				result += "-"
			}
			result += string(c + 32) // Convert to lowercase
		} else if c == '_' {
			result += "-"
		} else {
			result += string(c)
		}
	}
	return result
}

// isText checks if data is likely text or binary
func isText(data []byte) bool {
	for _, b := range data {
		if b < 32 && b != '\n' && b != '\r' && b != '\t' {
			return false
		}
		if b > 126 {
			return false
		}
	}
	return true
}
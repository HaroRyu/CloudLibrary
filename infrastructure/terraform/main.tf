
terraform {
  required_version = ">= 1.4"
}

# Infrastructure Kubernetes locale de CloudLibrary.
# Le cluster est provisionne avec Kind.

resource "terraform_data" "local_cluster" {

  triggers_replace = [
    filesha256("${path.module}/../kubernetes/kind.yaml"),
    filesha256("${path.module}/../kubernetes/app.yaml"),
    filesha256("${path.module}/../../scripts/deploy-local.sh"),
    filesha256("${path.module}/../../scripts/deploy-monitoring.sh"),
    filesha256("${path.module}/../../scripts/setup-tls.sh"),

    sha256(jsonencode({
      for file in fileset("${path.module}/../monitoring", "**") :
      file => filesha256("${path.module}/../monitoring/${file}")
    }))
  ]

  provisioner "local-exec" {
    command     = "bash scripts/deploy-local.sh"
    working_dir = "${path.module}/../.."
  }
}

output "context" {
  description = "Contexte Kubernetes de CloudLibrary"
  value       = "kind-cloudlibrary"
}

output "namespace" {
  description = "Namespace de developpement"
  value       = "library-dev"
}

output "application_url" {
  description = "URL locale HTTPS via le port-forward Traefik"
  value       = "https://library.local:8443"
}

output "monitoring_namespace" {
  description = "Namespace de supervision"
  value       = "monitoring"
}

output "grafana_url" {
  description = "URL Grafana via port-forward"
  value       = "http://localhost:3000"
}

output "prometheus_url" {
  description = "URL Prometheus via port-forward"
  value       = "http://localhost:9090"
}

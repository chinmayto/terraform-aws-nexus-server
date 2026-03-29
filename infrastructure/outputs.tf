output "nexus_hostname" {
  description = "Nexus public HTTPS URL via ALB"
  value       = "https://nexus.chinmayto.com"
}

output "nexus_certificate_arn" {
  description = "ACM certificate ARN for nexus.chinmayto.com"
  value       = aws_acm_certificate_validation.nexus.certificate_arn
}

output "alb_dns_name" {
  description = "ALB DNS name (use nexus_hostname for access)"
  value       = aws_lb.nexus.dns_name
}

output "nexus_public_ip" {
  description = "Elastic IP of the Nexus EC2 instance"
  value       = aws_eip.nexus.public_ip
}

output "nexus_ui_url" {
  description = "Nexus web UI via HTTPS"
  value       = "https://nexus.chinmayto.com"
}

################################################################################
# Repository URLs
# These are the standard Nexus OSS repository paths.
# Repositories must be created via the Nexus UI or REST API after first boot.
################################################################################

output "maven_releases_url" {
  description = "Maven releases repository"
  value       = "https://nexus.chinmayto.com/repository/maven-releases/"
}

output "maven_snapshots_url" {
  description = "Maven snapshots repository"
  value       = "https://nexus.chinmayto.com/repository/maven-snapshots/"
}

output "maven_central_proxy_url" {
  description = "Maven Central proxy repository"
  value       = "https://nexus.chinmayto.com/repository/maven-central/"
}

output "maven_public_group_url" {
  description = "Maven public group (combines releases + snapshots + central proxy)"
  value       = "https://nexus.chinmayto.com/repository/maven-public/"
}

output "npm_proxy_url" {
  description = "npm proxy repository"
  value       = "https://nexus.chinmayto.com/repository/npm-proxy/"
}

output "npm_hosted_url" {
  description = "npm hosted repository"
  value       = "https://nexus.chinmayto.com/repository/npm-hosted/"
}

output "pypi_proxy_url" {
  description = "PyPI proxy repository"
  value       = "https://nexus.chinmayto.com/repository/pypi-proxy/"
}

output "docker_hosted_url" {
  description = "Docker hosted registry"
  value       = "https://nexus.chinmayto.com:8082"
}

output "docker_proxy_url" {
  description = "Docker Hub proxy registry"
  value       = "https://nexus.chinmayto.com:8083"
}

output "nuget_proxy_url" {
  description = "NuGet proxy repository"
  value       = "https://nexus.chinmayto.com/repository/nuget-proxy/"
}

output "raw_hosted_url" {
  description = "Raw hosted repository (generic binaries)"
  value       = "https://nexus.chinmayto.com/repository/raw-hosted/"
}

output "ssh_command" {
  description = "SSH command to connect to the instance (requires key_name variable)"
  value       = "ssh -i <your-key.pem> ec2-user@${aws_eip.nexus.public_ip}"
}

output "nexus_admin_password_command" {
  description = "Command to retrieve the initial admin password via SSH"
  value       = "ssh -i <your-key.pem> ec2-user@${aws_eip.nexus.public_ip} 'sudo cat /opt/sonatype-work/nexus3/admin.password'"
}

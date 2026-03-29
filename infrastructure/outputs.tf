output "nexus_url" {
  description = "Nexus web UI"
  value       = "https://nexus.chinmayto.com"
}

output "ssh_command" {
  description = "SSH to the Nexus EC2 instance"
  value       = "ssh -i <your-key.pem> ec2-user@${aws_eip.nexus.public_ip}"
}

output "nexus_admin_password_command" {
  description = "Retrieve the initial admin password via SSH (default: nexusadmin)"
  value       = "ssh -i <your-key.pem> ec2-user@${aws_eip.nexus.public_ip} 'sudo cat /opt/nexus/sonatype-work/nexus3/admin.password'"
}

################################################################################
# Repository URLs
# Maven repos are pre-configured out of the box.
# All other repos must be created via the Nexus UI or REST API after first boot.
################################################################################

output "maven_releases_url" {
  description = "Maven releases repository"
  value       = "https://nexus.chinmayto.com/repository/maven-releases/"
}

output "maven_snapshots_url" {
  description = "Maven snapshots repository"
  value       = "https://nexus.chinmayto.com/repository/maven-snapshots/"
}

output "maven_public_group_url" {
  description = "Maven public group (releases + snapshots + central proxy)"
  value       = "https://nexus.chinmayto.com/repository/maven-public/"
}

output "raw_hosted_url" {
  description = "Raw hosted repository (Terraform artifacts, generic binaries)"
  value       = "https://nexus.chinmayto.com/repository/raw-hosted/"
}

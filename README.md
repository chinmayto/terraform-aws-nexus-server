---
title: Deploy a Free Sonatype Nexus Repository on AWS EC2 with Terraform
published: true
description: Step-by-step guide to deploying Sonatype Nexus OSS on an EC2 instance using Terraform, and connecting it to a Jenkins server running in a separate VPC to store build artifacts.
tags: aws, terraform, devops, cicd
cover_image: https://www.sonatype.com/hubfs/2023-Product-Screenshots/nxrm-oss-hero.png
---

## Introduction

Every CI/CD pipeline eventually needs a place to store build artifacts — JARs, Docker images, npm packages, you name it. [Sonatype Nexus Repository OSS](https://www.sonatype.com/products/sonatype-nexus-oss) is a free, open-source artifact repository manager that supports Maven, npm, PyPI, Docker, NuGet, and more.

In this post we will use Terraform to spin up a Nexus server on an AWS EC2 instance, then connect it to a Jenkins server running in a separate VPC so Jenkins can publish and resolve artifacts through Nexus.

---

## Architecture Overview

```
+-----------------------------+        +-----------------------------+
|       Nexus VPC             |        |       Jenkins VPC           |
|   (10.0.0.0/16)             |        |   (e.g. 10.1.0.0/16)       |
|                             |        |                             |
|  +----------------------+   |        |  +----------------------+   |
|  |  Public Subnet       |   |        |  |  EC2: Jenkins Server |   |
|  |  EC2: Nexus OSS      |<--+--------+--+  port 8081 (Maven)   |   |
|  |  Elastic IP          |   |  VPC   |  |  port 8082 (Docker)  |   |
|  |  t3.medium / 50GB    |   | Peering|  +----------------------+   |
|  +----------------------+   |        |                             |
+-----------------------------+        +-----------------------------+
```

- Nexus runs on a dedicated VPC with a public subnet and Elastic IP
- Jenkins lives in a separate VPC (an existing CI/CD VPC)
- VPC Peering connects the two privately — no traffic over the public internet
- Nexus stores Maven, Docker, npm, PyPI, NuGet, and raw artifacts

---

## Prerequisites

- AWS CLI configured (`aws configure`)
- Terraform >= 1.3.0
- An EC2 key pair (optional, for SSH access)
- An S3 bucket for Terraform remote state

---

## Project Structure

```
infrastructure/
├── providers.tf    # terraform block, S3 backend, AWS provider
├── main.tf         # VPC, subnet, IGW, route tables
├── ec2.tf          # EC2 instance, security group, IAM, Elastic IP
├── dns.tf          # Route53 record, ACM certificate, DNS validation
├── userdata.sh     # Nexus install script
├── variables.tf    # Input variables
└── outputs.tf      # Repository URLs and connection info
```

---

## Step 1 — Terraform Backend & Provider

We use the S3 native backend with file-based locking (`use_lockfile = true`) — no DynamoDB table needed.

```hcl
# providers.tf
terraform {
  required_version = ">= 1.3.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket                     = "your-terraform-state-bucket"
    key                        = "nexus-server/terraform.tfstate"
    region                     = "us-east-1"
    encrypt                    = true
    use_lockfile               = true
    skip_requesting_account_id = false
  }
}

provider "aws" {
  region = var.aws_region
}
```

---

## Step 2 — VPC & Networking

A minimal VPC with a single public subnet, internet gateway, and route table.

```hcl
# main.tf
resource "aws_vpc" "nexus" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags = { Name = "nexus-vpc" }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.nexus.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = true
  tags = { Name = "nexus-public-subnet" }
}

resource "aws_internet_gateway" "nexus" {
  vpc_id = aws_vpc.nexus.id
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.nexus.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.nexus.id
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
```

---

## Step 3 — EC2 Instance & Security Group

Nexus is a JVM application — `t3.medium` (2 vCPU, 4GB RAM) is the practical minimum. We attach a 50GB encrypted gp3 volume for artifact storage.

The security group opens:
- `8081` — Nexus web UI and all repository formats
- `8082` — Docker hosted registry
- `8083` — Docker proxy/group registry
- `22` — SSH (restrict to your IP in production)

```hcl
# ec2.tf (excerpt)
resource "aws_instance" "nexus" {
  ami                    = data.aws_ami.amazon_linux2.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.nexus.id]
  iam_instance_profile   = aws_iam_instance_profile.nexus.name

  root_block_device {
    volume_type = "gp3"
    volume_size = 50
    encrypted   = true
  }

  user_data = templatefile("${path.module}/userdata.sh", {
    nexus_version = var.nexus_version
  })
}

resource "aws_eip" "nexus" {
  instance   = aws_instance.nexus.id
  domain     = "vpc"
  depends_on = [aws_internet_gateway.nexus]
}
```

---

## Step 4 — Automated Nexus Installation (userdata.sh)

The user data script installs Java 8, downloads Nexus OSS, and registers it as a systemd service so it survives reboots.

```bash
#!/bin/bash
NEXUS_VERSION="${nexus_version}"
DOWNLOAD_URL="https://download.sonatype.com/nexus/3/nexus-$NEXUS_VERSION-unix.tar.gz"

yum update -y
yum install -y java-1.8.0-openjdk-devel wget

useradd -r -m -d /opt/nexus -s /bin/bash nexus

cd /tmp
wget -q "$DOWNLOAD_URL" -O nexus.tar.gz
tar -xzf nexus.tar.gz -C /opt
mv /opt/nexus-* /opt/nexus/nexus

echo 'run_as_user="nexus"' > /opt/nexus/nexus/bin/nexus.rc
chown -R nexus:nexus /opt/nexus /opt/sonatype-work

systemctl enable nexus && systemctl start nexus
```

Nexus takes about 2-3 minutes to fully start on first boot.

---

## Step 5 — DNS, TLS Certificate & Automatic Validation

We use Route53 and ACM to give Nexus a proper HTTPS hostname (`https://nexus.chinmayto.com`). ACM DNS validation automatically creates the required CNAME records in Route53 and waits for the certificate to be issued before Terraform proceeds.

```hcl
# dns.tf

# Look up the existing hosted zone
data "aws_route53_zone" "main" {
  name         = "chinmayto.com"
  private_zone = false
}

# Request the certificate
resource "aws_acm_certificate" "nexus" {
  domain_name       = "nexus.chinmayto.com"
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# Create the CNAME validation records automatically
resource "aws_route53_record" "nexus_cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.nexus.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      type   = dvo.resource_record_type
      record = dvo.resource_record_value
    }
  }

  zone_id         = data.aws_route53_zone.main.zone_id
  name            = each.value.name
  type            = each.value.type
  ttl             = 60
  records         = [each.value.record]
  allow_overwrite = true
}

# Wait for ACM to confirm the cert is issued
resource "aws_acm_certificate_validation" "nexus" {
  certificate_arn         = aws_acm_certificate.nexus.arn
  validation_record_fqdns = [for r in aws_route53_record.nexus_cert_validation : r.fqdn]
}

# A record pointing the subdomain to the Elastic IP
resource "aws_route53_record" "nexus" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "nexus.chinmayto.com"
  type    = "A"
  ttl     = 300
  records = [aws_eip.nexus.public_ip]
}
```

> The `chinmayto.com` hosted zone must already exist in your AWS account. The certificate is provisioned and validated automatically — no manual DNS steps needed.

> Note: the ACM cert is ready for use with an ALB or nginx reverse proxy for HTTPS termination. Nexus itself does not natively terminate TLS.

---

## Step 6 — Deploy

```bash
cd infrastructure
terraform init
terraform apply -var="key_name=my-keypair"
```

Once complete, grab the outputs:

```bash
terraform output
```

```
nexus_hostname          = "https://nexus.chinmayto.com"
nexus_certificate_arn   = "arn:aws:acm:us-east-1:xxxxxxxxxxxx:certificate/..."
nexus_ui_url            = "http://<elastic-ip>:8081"
maven_releases_url      = "http://<elastic-ip>:8081/repository/maven-releases/"
maven_snapshots_url     = "http://<elastic-ip>:8081/repository/maven-snapshots/"
maven_public_group_url  = "http://<elastic-ip>:8081/repository/maven-public/"
docker_hosted_url       = "http://<elastic-ip>:8082"
npm_proxy_url           = "http://<elastic-ip>:8081/repository/npm-proxy/"
pypi_proxy_url          = "http://<elastic-ip>:8081/repository/pypi-proxy/"
```

Get the initial admin password:

```bash
ssh -i my-keypair.pem ec2-user@<elastic-ip> \
  'sudo cat /opt/nexus/sonatype-work/nexus3/admin.password'
```

Log in at `http://<elastic-ip>:8081` with username `admin` and the password above, then follow the setup wizard to set a new password.

---

## Step 7 — Connect Jenkins from Another VPC

Since Jenkins runs in a separate VPC, the cleanest approach is VPC Peering — traffic stays on the AWS private network and never touches the public internet.

### Set up VPC Peering

```hcl
resource "aws_vpc_peering_connection" "nexus_jenkins" {
  vpc_id      = aws_vpc.nexus.id
  peer_vpc_id = "<jenkins-vpc-id>"
  auto_accept = true
  tags = { Name = "nexus-jenkins-peering" }
}

# Route from Nexus VPC to Jenkins VPC
resource "aws_route" "nexus_to_jenkins" {
  route_table_id            = aws_route_table.public.id
  destination_cidr_block    = "<jenkins-vpc-cidr>"
  vpc_peering_connection_id = aws_vpc_peering_connection.nexus_jenkins.id
}
```

Also add a matching route on the Jenkins side pointing back to the Nexus VPC CIDR, and update the Nexus security group to allow inbound on `8081`/`8082`/`8083` from the Jenkins VPC CIDR only instead of `0.0.0.0/0`.

### Configure Jenkins to publish to Nexus

**Maven** — add to `pom.xml` or Jenkins global Maven settings:

```xml
<distributionManagement>
  <repository>
    <id>nexus-releases</id>
    <url>http://<nexus-private-ip>:8081/repository/maven-releases/</url>
  </repository>
  <snapshotRepository>
    <id>nexus-snapshots</id>
    <url>http://<nexus-private-ip>:8081/repository/maven-snapshots/</url>
  </snapshotRepository>
</distributionManagement>
```

**Docker** — from the Jenkins EC2:

```bash
docker login <nexus-private-ip>:8082
docker tag myapp:latest <nexus-private-ip>:8082/myapp:latest
docker push <nexus-private-ip>:8082/myapp:latest
```

**npm** — in your Jenkins pipeline:

```bash
npm config set registry http://<nexus-private-ip>:8081/repository/npm-proxy/
npm publish --registry http://<nexus-private-ip>:8081/repository/npm-hosted/
```

Once VPC peering is in place, always use the private IP of the Nexus instance (not the Elastic IP) for Jenkins to Nexus communication.

---

## Repository Reference

| Format | Type | URL |
|--------|------|-----|
| Maven | releases | `:8081/repository/maven-releases/` |
| Maven | snapshots | `:8081/repository/maven-snapshots/` |
| Maven | group (all) | `:8081/repository/maven-public/` |
| npm | hosted | `:8081/repository/npm-hosted/` |
| npm | proxy (npmjs) | `:8081/repository/npm-proxy/` |
| PyPI | proxy | `:8081/repository/pypi-proxy/` |
| Docker | hosted | `:8082` |
| Docker | proxy (Hub) | `:8083` |
| NuGet | proxy | `:8081/repository/nuget-proxy/` |
| Raw | hosted | `:8081/repository/raw-hosted/` |

Maven repos (releases, snapshots, central, public group) come pre-configured out of the box. npm, PyPI, Docker, NuGet, and raw repos need to be created via Settings > Repositories in the Nexus UI.

---

## Cleanup

```bash
terraform destroy
```

---

## Summary

With about 200 lines of Terraform and a userdata script, you get a fully functional Nexus OSS artifact repository on AWS — free, self-hosted, supporting every major package format, with a proper DNS hostname and an ACM certificate ready for HTTPS termination. VPC Peering keeps the Jenkins to Nexus traffic private and secure without any extra cost.

The full source code is available in this repository.

################################################################################
# Latest Amazon Linux 2 AMI
################################################################################

data "aws_ami" "amazon_linux2" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

################################################################################
# Security Group
################################################################################

resource "aws_security_group" "nexus" {
  name        = "nexus-sg"
  description = "Security group for Sonatype Nexus OSS"
  vpc_id      = aws_vpc.nexus.id

  # Nexus web UI — only accept traffic from the ALB security group
  ingress {
    description     = "Nexus Web UI from ALB"
    from_port       = 8081
    to_port         = 8081
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  # Docker hosted repository (HTTP)
  ingress {
    description = "Docker hosted repo"
    from_port   = 8082
    to_port     = 8082
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  # Docker proxy/group repository (HTTP)
  ingress {
    description = "Docker proxy/group repo"
    from_port   = 8083
    to_port     = 8083
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  # SSH access
  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "nexus-sg" }
}

################################################################################
# IAM Role (optional SSM access)
################################################################################

resource "aws_iam_role" "nexus" {
  name = "nexus-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.nexus.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "nexus" {
  name = "nexus-instance-profile"
  role = aws_iam_role.nexus.name
}

################################################################################
# EC2 Instance
################################################################################

resource "aws_instance" "nexus" {
  ami                    = data.aws_ami.amazon_linux2.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.nexus.id]
  iam_instance_profile   = aws_iam_instance_profile.nexus.name
  key_name               = var.key_name != "" ? var.key_name : null

  # 50 GB root volume — Nexus needs space for artifact storage
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 50
    delete_on_termination = true
    encrypted             = true
  }

  user_data = templatefile("${path.module}/userdata.sh", {
    nexus_version = var.nexus_version
  })

  tags = { Name = "nexus-server" }
}

################################################################################
# Elastic IP
################################################################################

resource "aws_eip" "nexus" {
  instance = aws_instance.nexus.id
  domain   = "vpc"

  tags = { Name = "nexus-eip" }

  depends_on = [aws_internet_gateway.nexus]
}

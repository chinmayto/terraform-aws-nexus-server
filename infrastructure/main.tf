################################################################################
# VPC
################################################################################

resource "aws_vpc" "nexus" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "nexus-vpc" }
}

################################################################################
# Public Subnet
################################################################################

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.nexus.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = true

  tags = { Name = "nexus-public-subnet" }
}

################################################################################
# Internet Gateway
################################################################################

resource "aws_internet_gateway" "nexus" {
  vpc_id = aws_vpc.nexus.id

  tags = { Name = "nexus-igw" }
}

################################################################################
# Public Subnet 2 (second AZ — required for ALB)
################################################################################

resource "aws_subnet" "public2" {
  vpc_id                  = aws_vpc.nexus.id
  cidr_block              = var.public_subnet2_cidr
  availability_zone       = var.availability_zone2
  map_public_ip_on_launch = true

  tags = { Name = "nexus-public-subnet-2" }
}

resource "aws_route_table_association" "public2" {
  subnet_id      = aws_subnet.public2.id
  route_table_id = aws_route_table.public.id
}

################################################################################
# Route Table
################################################################################

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.nexus.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.nexus.id
  }

  tags = { Name = "nexus-public-rt" }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

################################################################################
# Security Group - ALB (public HTTPS/HTTP traffic)
################################################################################

resource "aws_security_group" "alb" {
  name        = "nexus-alb-sg"
  description = "Allow HTTPS and HTTP inbound to ALB"
  vpc_id      = aws_vpc.nexus.id

  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  ingress {
    description = "HTTP redirect"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "nexus-alb-sg" }
}

################################################################################
# Application Load Balancer
################################################################################

resource "aws_lb" "nexus" {
  name               = "nexus-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = [aws_subnet.public.id, aws_subnet.public2.id]

  tags = { Name = "nexus-alb" }
}

################################################################################
# Target Group (forwards to Nexus on port 8081)
################################################################################

resource "aws_lb_target_group" "nexus" {
  name        = "nexus-tg"
  port        = 8081
  protocol    = "HTTP"
  vpc_id      = aws_vpc.nexus.id
  target_type = "instance"

  health_check {
    path                = "/"
    protocol            = "HTTP"
    port                = "8081"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 30
    timeout             = 10
    matcher             = "200-399"
  }

  tags = { Name = "nexus-tg" }
}

################################################################################
# Target Group Attachment
################################################################################

resource "aws_lb_target_group_attachment" "nexus" {
  target_group_arn = aws_lb_target_group.nexus.arn
  target_id        = aws_instance.nexus.id
  port             = 8081
}

################################################################################
# HTTPS Listener (port 443) — terminates TLS with ACM cert
################################################################################

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.nexus.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate_validation.nexus.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.nexus.arn
  }
}

################################################################################
# HTTP Listener (port 80) — redirects to HTTPS
################################################################################

resource "aws_lb_listener" "http_redirect" {
  load_balancer_arn = aws_lb.nexus.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

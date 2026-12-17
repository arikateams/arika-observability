# EC2 Instance
resource "aws_instance" "arika" {
  count                  = var.instance_count
  ami                    = var.ami_id
  instance_type          = var.instance_type
  key_name               = aws_key_pair.arika.key_name
  vpc_security_group_ids = [aws_security_group.arika_sg.id]

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  tags = {
    Name        = "arika-${var.environment}-${count.index + 1}"
    Environment = var.environment
    Project     = "arika"
    CostCenter  = var.cost_center
    Owner       = var.owner
    ManagedBy   = "terraform"
  }

  provisioner "local-exec" {
    command = "sleep 30"
  }
}

# Security Group
resource "aws_security_group" "arika_sg" {
  name        = "arika-server-sg-${var.environment}"
  description = "Security group for arika application"

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 3001
    to_port     = 3002
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}


resource "tls_private_key" "arika-private_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# 2. Register the public key with AWS
resource "aws_key_pair" "arika" {
  key_name   = var.key_name
  public_key = tls_private_key.arika-private_key.public_key_openssh
}

# 3. Save the private key (.pem) to your local machine
resource "local_file" "private_key" {
  content         = tls_private_key.arika-private_key.private_key_pem
  filename        = "${var.private_key_path}/${var.key_name}.pem"
  file_permission = "0400"
}

# Elastic IP
resource "aws_eip" "arika_eip" {
  # Attached to the first instance when count > 1
  instance = aws_instance.arika[0].id
  domain   = "vpc"

  tags = {
    Name = "arika-server-eip-${var.environment}"
  }
}
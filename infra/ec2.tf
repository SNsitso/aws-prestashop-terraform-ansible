resource "aws_key_pair" "admin" {
  key_name   = "${local.name}-admin"
  public_key = var.ssh_public_key
}

resource "aws_instance" "web" {
  ami                    = var.web_ami_id
  instance_type          = var.web_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.web.id]
  key_name               = aws_key_pair.admin.key_name

  # L'adresse publique est portée par l'Elastic IP ci-dessous.
  associate_public_ip_address = false

  # Crédits CPU standard : pas de surcoût en cas de pic prolongé.
  credit_specification {
    cpu_credits = "standard"
  }

  # IMDSv2 obligatoire.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.web_root_volume_size
    encrypted             = true
    delete_on_termination = true
  }

  tags = { Name = "${local.name}-web" }
}

resource "aws_eip" "web" {
  domain   = "vpc"
  instance = aws_instance.web.id

  tags = { Name = "${local.name}-web-eip" }

  depends_on = [aws_internet_gateway.main]
}

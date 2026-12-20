resource "aws_db_subnet_group" "shop" {
  name        = "${local.name}-db-subnets"
  description = "Sous-reseaux prives RDS (zones A et B)"
  subnet_ids  = aws_subnet.private[*].id

  tags = { Name = "${local.name}-db-subnets" }
}

# PrestaShop 9.2.1 n'expose aucune option TLS pour sa connexion MySQL
# (classes/db/DbPDO.php et app/config/doctrine.yml) : imposer TLS côté
# serveur l'empêcherait de se connecter. Le paramètre est donc fixé
# explicitement à 0. Le trafic reste privé (même VPC, même zone), et les
# connexions d'Ansible (compte maître, contrôles) utilisent TLS vérifié.
resource "aws_db_parameter_group" "shop" {
  name        = "${local.name}-mysql84"
  family      = "mysql8.4"
  description = "PrestaShop : TLS non impose (non supporte par PrestaShop)"

  parameter {
    name  = "require_secure_transport"
    value = "0"
  }
}

resource "aws_db_instance" "shop" {
  identifier     = "${local.name}-mysql"
  engine         = "mysql"
  engine_version = var.db_engine_version
  instance_class = var.db_instance_class

  allocated_storage = var.db_allocated_storage
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = var.db_name
  username = var.db_master_username

  # Mot de passe maître généré et conservé par AWS Secrets Manager :
  # Terraform ne le lit ni ne l'affiche.
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.shop.name
  vpc_security_group_ids = [aws_security_group.db.id]
  parameter_group_name   = aws_db_parameter_group.shop.name
  publicly_accessible    = false
  multi_az               = false
  availability_zone      = var.availability_zones[0] # même zone qu'EC2
  ca_cert_identifier     = "rds-ca-rsa2048-g1"

  backup_retention_period    = var.db_backup_retention_days
  auto_minor_version_upgrade = true
  copy_tags_to_snapshot      = true

  deletion_protection       = var.db_deletion_protection
  skip_final_snapshot       = var.db_skip_final_snapshot
  final_snapshot_identifier = var.db_skip_final_snapshot ? null : "${local.name}-mysql-final"

  tags = { Name = "${local.name}-mysql" }
}

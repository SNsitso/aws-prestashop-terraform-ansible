# Les groupes sont créés sans règle en ligne : Terraform retire alors la règle
# de sortie "tout autorisé" par défaut, et chaque flux est déclaré ci-dessous.
# Le résolveur DNS du VPC et Amazon Time Sync ne sont pas filtrés par les
# groupes de sécurité : aucune règle n'est nécessaire pour eux.

resource "aws_security_group" "web" {
  name        = "${local.name}-sg-web"
  description = "Serveur web PrestaShop"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "sg-web" }
}

resource "aws_security_group" "db" {
  name        = "${local.name}-sg-db"
  description = "RDS MySQL, accessible uniquement depuis sg-web"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "sg-db" }
}

# ---------------------------------------------------------------------------
# sg-web : entrées
# ---------------------------------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "web_ssh" {
  security_group_id = aws_security_group.web.id
  description       = "SSH et Ansible depuis le poste d'administration"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = var.admin_cidr
}

resource "aws_vpc_security_group_ingress_rule" "web_http" {
  security_group_id = aws_security_group.web.id
  description       = "Defi ACME HTTP-01 et redirection HTTPS"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "web_https" {
  for_each = toset(var.https_allowed_cidrs)

  security_group_id = aws_security_group.web.id
  description       = "Boutique en HTTPS"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = each.value
}

# ---------------------------------------------------------------------------
# sg-web : sorties (paquets, téléchargements, Let's Encrypt, RDS)
# ---------------------------------------------------------------------------

resource "aws_vpc_security_group_egress_rule" "web_http_out" {
  security_group_id = aws_security_group.web.id
  description       = "Depots de paquets en HTTP"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "web_https_out" {
  security_group_id = aws_security_group.web.id
  description       = "Telechargements, API Let's Encrypt et AWS"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "web_mysql_out" {
  security_group_id            = aws_security_group.web.id
  description                  = "Connexion a RDS MySQL"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = aws_security_group.db.id
}

# ---------------------------------------------------------------------------
# sg-db : MySQL depuis sg-web uniquement (aucune sortie nécessaire)
# ---------------------------------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "db_mysql_from_web" {
  security_group_id            = aws_security_group.db.id
  description                  = "MySQL depuis sg-web"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = aws_security_group.web.id
}

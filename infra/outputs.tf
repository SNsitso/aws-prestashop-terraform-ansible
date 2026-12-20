# Inventaire Ansible, sans aucun secret : l'ARN identifie le secret RDS sans
# exposer sa valeur. Usage :
#   terraform -chdir=infra output -json ansible_inventory > ansible/inventory/aws.yml
output "ansible_inventory" {
  description = "Inventaire Ansible (JSON accepté par le lecteur YAML d'Ansible)."
  value = {
    all = {
      children = {
        web_servers = {
          hosts = {
            web_aws = {
              ansible_host               = aws_eip.web.public_ip
              ansible_user               = "ubuntu"
              ansible_python_interpreter = "/usr/bin/python3"
              prestashop_domain          = var.shop_domain
              prestashop_db_host         = aws_db_instance.shop.address
              prestashop_db_port         = aws_db_instance.shop.port
              prestashop_db_name         = aws_db_instance.shop.db_name
              rds_master_secret_arn      = aws_db_instance.shop.master_user_secret[0].secret_arn
              rds_region                 = var.aws_region
              admin_cidr                 = var.admin_cidr
            }
          }
        }
      }
    }
  }
}

output "web_public_ip" {
  description = "Elastic IP du serveur web, cible de l'enregistrement DNS A."
  value       = aws_eip.web.public_ip
}

output "web_instance_id" {
  description = "Identifiant de l'instance EC2 (empreintes SSH : aws ec2 get-console-output --instance-id <id> --latest)."
  value       = aws_instance.web.id
}

output "rds_endpoint" {
  description = "Adresse privée de RDS, résolvable depuis le VPC uniquement."
  value       = aws_db_instance.shop.address
}

output "dns_record_to_create" {
  description = "Enregistrement DNS à créer à la main chez le fournisseur du domaine."
  value       = "${var.shop_domain}. A ${aws_eip.web.public_ip}"
}

output "cloudwatch_dashboard_url" {
  description = "Lien vers le tableau de bord CloudWatch."
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards/dashboard/${aws_cloudwatch_dashboard.shop.dashboard_name}"
}

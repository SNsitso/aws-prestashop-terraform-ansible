# ---------------------------------------------------------------------------
# Contexte
# ---------------------------------------------------------------------------

variable "aws_region" {
  description = "Région AWS unique du laboratoire."
  type        = string
  default     = "eu-west-3"
}

variable "availability_zones" {
  description = "Deux zones de disponibilité de la région. La première accueille EC2 et RDS ; la seconde complète le groupe de sous-réseaux RDS."
  type        = list(string)
  default     = ["eu-west-3a", "eu-west-3b"]

  validation {
    condition     = length(var.availability_zones) == 2 && length(distinct(var.availability_zones)) == 2
    error_message = "Indiquer exactement deux zones de disponibilité distinctes."
  }
}

variable "project" {
  description = "Nom du projet, utilisé dans les noms et l'étiquette Project."
  type        = string
  default     = "prestashop-lab"
}

variable "environment" {
  description = "Nom de l'environnement (étiquette Environment)."
  type        = string
  default     = "demo"
}

variable "delete_after" {
  description = "Date prévue de suppression du laboratoire, au format AAAA-MM-JJ (étiquette DeleteAfter)."
  type        = string

  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}$", var.delete_after))
    error_message = "Utiliser le format AAAA-MM-JJ."
  }
}

# ---------------------------------------------------------------------------
# Réseau et accès
# ---------------------------------------------------------------------------

variable "vpc_cidr" {
  description = "Plage d'adresses du VPC."
  type        = string
  default     = "10.20.0.0/16"
}

variable "public_subnet_cidr" {
  description = "Sous-réseau public du serveur web (zone A)."
  type        = string
  default     = "10.20.1.0/24"
}

variable "private_subnet_cidrs" {
  description = "Sous-réseaux privés de RDS (zones A et B), sans route vers Internet."
  type        = list(string)
  default     = ["10.20.11.0/24", "10.20.12.0/24"]

  validation {
    condition     = length(var.private_subnet_cidrs) == 2
    error_message = "Indiquer exactement deux sous-réseaux privés."
  }
}

variable "admin_cidr" {
  description = "IP publique du poste d'administration en /32, autorisée en SSH (22)."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && endswith(var.admin_cidr, "/32")
    error_message = "admin_cidr doit être une adresse IPv4 en /32, par exemple 203.0.113.10/32."
  }
}

variable "https_allowed_cidrs" {
  description = "Plages autorisées en HTTPS (443). Commencer par l'IP du démonstrateur en /32 ; [\"0.0.0.0/0\"] ouvre la boutique au public."
  type        = list(string)

  validation {
    condition     = length(var.https_allowed_cidrs) > 0 && alltrue([for c in var.https_allowed_cidrs : can(cidrhost(c, 0))])
    error_message = "Indiquer au moins une plage IPv4 valide."
  }
}

variable "shop_domain" {
  description = "Nom DNS de la boutique, sans protocole (ex. shop.example.com). L'enregistrement A est créé à la main vers l'Elastic IP."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.shop_domain))
    error_message = "Indiquer un nom DNS en minuscules, sans protocole ni chemin."
  }
}

# ---------------------------------------------------------------------------
# Serveur web
# ---------------------------------------------------------------------------

variable "ssh_public_key" {
  description = "Contenu de la clé SSH publique dédiée au laboratoire (seule la clé publique est importée)."
  type        = string

  validation {
    condition     = can(regex("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)) ", var.ssh_public_key))
    error_message = "Fournir une clé publique OpenSSH (ssh-ed25519, ssh-rsa ou ecdsa)."
  }
}

variable "web_ami_id" {
  description = "AMI Ubuntu 24.04 LTS officielle (Canonical) de la région, figée pour éviter un remplacement inattendu d'EC2. Voir terraform.tfvars.example pour la retrouver."
  type        = string

  validation {
    condition     = can(regex("^ami-[0-9a-f]{8,17}$", var.web_ami_id))
    error_message = "Identifiant d'AMI invalide."
  }
}

variable "web_instance_type" {
  description = "Type d'instance web, au moins 2 Gio de mémoire. L'architecture doit correspondre à l'AMI (t3 = x86_64)."
  type        = string
  default     = "t3.small"
}

variable "web_root_volume_size" {
  description = "Taille du volume EBS racine en Gio (système et fichiers de la boutique)."
  type        = number
  default     = 20
}

# ---------------------------------------------------------------------------
# Base de données
# ---------------------------------------------------------------------------

variable "db_engine_version" {
  description = "Version de MySQL sur RDS. Une version majeure (8.4) laisse RDS choisir la version mineure par défaut."
  type        = string
  default     = "8.4"
}

variable "db_instance_class" {
  description = "Classe de l'instance RDS."
  type        = string
  default     = "db.t4g.micro"
}

variable "db_allocated_storage" {
  description = "Stockage alloué à RDS en Gio."
  type        = number
  default     = 20
}

variable "db_name" {
  description = "Schéma créé par RDS pour la boutique."
  type        = string
  default     = "prestashop_db"
}

variable "db_master_username" {
  description = "Compte maître RDS, distinct du compte applicatif de la boutique. Son mot de passe est géré par Secrets Manager."
  type        = string
  default     = "rds_admin"
}

variable "db_backup_retention_days" {
  description = "Rétention des sauvegardes automatiques RDS, en jours."
  type        = number
  default     = 1
}

variable "db_deletion_protection" {
  description = "Protection contre la suppression de l'instance RDS. À désactiver par un apply séparé avant le nettoyage."
  type        = bool
  default     = true
}

variable "db_skip_final_snapshot" {
  description = "Ne pas créer d'instantané final lors de la suppression de RDS. false conserve un instantané (facturé)."
  type        = bool
  default     = false
}

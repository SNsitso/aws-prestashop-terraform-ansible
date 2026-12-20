# PrestaShop on AWS with Terraform and Ansible

![Terraform](https://img.shields.io/badge/Terraform-IaC-7B42BC?logo=terraform&logoColor=white)
![Ansible](https://img.shields.io/badge/Ansible-configuration-EE0000?logo=ansible&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-EC2%20%7C%20RDS-FF9900?logo=amazonwebservices&logoColor=white)
![PrestaShop](https://img.shields.io/badge/PrestaShop-9.2.1-DF0067?logo=prestashop&logoColor=white)
![Status](https://img.shields.io/badge/status-work%20in%20progress-lightgrey)

This project deploys a demo PrestaShop store on AWS.

- **Terraform** builds the infrastructure: network, EC2 web server, Amazon RDS for MySQL database and CloudWatch monitoring.
- **Ansible** configures the server, then installs the store without using the web wizard: Apache, PHP, HTTPS certificate and a command-line PrestaShop installation.

It follows on from the local lab [Reference-Ansible-project](https://github.com/SNsitso/Reference-Ansible-project). That lab ran two Vagrant virtual machines: one hosted MySQL, the other PrestaShop.

> **Status: work in progress.**
> - **In place:** the Terraform code and the three Ansible roles (`prestashop`, `rds_bootstrap`, `tls`). They pass `terraform validate`, `ansible-playbook --syntax-check` and `ansible-lint` (production profile).
> - **Not done yet:** no AWS deployment has been validated.
>
> This README will be updated with the results actually obtained.

## Goal

At the end of the deployment, a visitor opens the store over HTTPS, picks a demo product and adds it to the cart. The deployment must also be **repeatable**:

- running the playbook a second time keeps the catalog and settings, and aims for `changed=0`;
- `terraform plan` then reports no changes.

The store uses fictitious data only. The following are out of scope:

- migrating existing data;
- real payments;
- high availability.

## From the local lab to AWS

| Item | Vagrant lab | AWS version |
| --- | --- | --- |
| Infrastructure | Vagrant + VirtualBox, two Ubuntu 20.04 VMs | Terraform: VPC, EC2 Ubuntu 24.04, RDS |
| Database | MySQL installed by the `mysql` role | Amazon RDS MySQL 8.4, private, encrypted |
| Ansible controller | MySQL VM | Local workstation (Ubuntu or WSL) |
| PHP / PrestaShop | PHP 7.4 (PPA) / PrestaShop 8.1.2 | PHP 8.3 (Ubuntu packages) / PrestaShop 9.2.1 |
| Store installation | Manual web wizard | `install/index_cli.php` CLI, idempotent |
| Access | HTTP on `localhost:8081` | HTTPS (Let's Encrypt) on a subdomain |
| SSH host keys | Not checked | Checked (`host_key_checking = True`) |

## Architecture

```mermaid
flowchart TB
    TF["Terraform on the workstation"] -->|AWS API| AWS["AWS resources"]
    PC["Ansible on the workstation"] -->|SSH 22| WEB
    CLIENT["Browser"] -->|HTTPS 443| WEB
    subgraph VPC["VPC 10.20.0.0/16"]
        subgraph PUBLIC["Public subnet 10.20.1.0/24"]
            WEB["EC2 Ubuntu · Apache · PHP · PrestaShop"]
        end
        subgraph PRIVATE["Private subnets 10.20.11.0/24 and 10.20.12.0/24"]
            DB[("RDS MySQL · Single-AZ")]
        end
        WEB -->|MySQL 3306| DB
    end
    AWS -.->|Provisions| WEB
    AWS -.->|Provisions| DB
    WEB -.->|Metrics| CW["CloudWatch"]
    DB -.->|Metrics| CW
```

- **Region:** a single one, for example `eu-west-3` (Paris).
- **Web server:**
  - the EC2 instance sits in a public subnet, behind an Elastic IP that keeps its DNS name stable;
  - its EBS volume is encrypted and IMDSv2 is required;
  - CPU credits are set to `standard`, so there is no extra cost during a sustained spike.
- **Database:**
  - RDS uses a group of private subnets in two zones, with no route to the Internet and `publicly_accessible = false`;
  - PrestaShop 9.2.1 cannot use TLS for its database connection, so TLS is not enforced on the server. The store traffic stays on private subnets, and Ansible's own SQL checks use verified TLS;
  - the master password is managed by AWS Secrets Manager (`manage_master_user_password`), so Terraform never reads or displays it.

### Allowed network flows

| Target | Port | Source | Purpose |
| --- | --- | --- | --- |
| `sg-web` | 22 | Admin IP as `/32` | SSH and Ansible |
| `sg-web` | 80 | Internet | ACME HTTP-01 challenge and HTTPS redirect |
| `sg-web` | 443 | Demo IP as `/32`, then public if desired | Store |
| `sg-db` | 3306 | `sg-web` group only | PrestaShop connection to RDS |

Outbound traffic from `sg-web` is limited to:

- ports 80 and 443, for packages, downloads and Let's Encrypt;
- port 3306 towards `sg-db`.

`sg-db` has no outbound rules.

## Repository layout

```text
.
├── infra/                         # Terraform
│   ├── versions.tf  variables.tf  # Versions, region, domain, sizes, allowed CIDR
│   ├── network.tf   security.tf   # VPC, subnets, routes, security groups
│   ├── ec2.tf       rds.tf        # Web server, Elastic IP, database and backups
│   ├── monitoring.tf outputs.tf   # CloudWatch dashboard, Ansible inventory
│   └── terraform.tfvars.example   # Example values, no credentials
├── ansible/
│   ├── ansible.cfg  requirements.yml  site.yml
│   ├── vault.yml.example          # Vault keys, without values
│   ├── inventory/
│   │   ├── aws.yml                # Generated by Terraform, ignored by Git
│   │   └── group_vars/all/        # Shared variables + encrypted vault.yml (local)
│   └── roles/
│       ├── prestashop/            # Taken from the lab, adapted to AWS
│       ├── rds_bootstrap/         # Application SQL account created from EC2
│       └── tls/                   # Let's Encrypt certificate (Certbot webroot)
└── docs/
    ├── demo.md                    # Demo scenario
    └── screenshots/               # Evidence, no secrets
```

## Prerequisites

- **Tools:** Git, AWS CLI v2, Terraform ≥ 1.6, Ansible, Python 3, OpenSSH, `curl` and `dig`.
- **Python on the controller:** `boto3` and `botocore`, for the Secrets Manager lookup (`python3 -m pip install boto3 botocore`, ideally in a virtual environment).
- **AWS profile:** a least-privilege profile. The examples assume it is named `prestashop-lab`. Besides creating the resources, it needs `secretsmanager:GetSecretValue` on the RDS master secret only (ARN in the `ansible_inventory` output).
- **SSH key:** a dedicated key for the project, loaded into the SSH agent.
- **Domain:** a subdomain whose DNS records you can edit.
- **Budget:** an [AWS Budgets](https://aws.amazon.com/aws-cost-management/aws-budgets/) alert. An alert notifies you but does not stop any resource.

```bash
export AWS_PROFILE=prestashop-lab
export AWS_REGION=eu-west-3
export ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
aws sts get-caller-identity
```

## Deployment

> The commands below describe the planned procedure. They will be confirmed after the first real deployment.

### 1. Infrastructure

```bash
cp infra/terraform.tfvars.example infra/terraform.tfvars   # then fill in the values
terraform -chdir=infra fmt -recursive
terraform -chdir=infra init
terraform -chdir=infra validate
terraform -chdir=infra plan -out=demo.tfplan
```

The Ubuntu AMI is pinned in `terraform.tfvars`, which avoids an unexpected replacement of the instance. Its ID can be looked up with:

```bash
aws ssm get-parameter --region eu-west-3 \
  --name /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id \
  --query Parameter.Value --output text
```

Review the plan before applying it: billable resources, inbound rules, encryption and deletion policy. **The next command creates billable resources.**

```bash
terraform -chdir=infra apply demo.tfplan
terraform -chdir=infra output -json ansible_inventory > ansible/inventory/aws.yml
ansible-inventory -i ansible/inventory/aws.yml --graph
```

Then create a DNS A record pointing to the Elastic IP (see the `dns_record_to_create` output) and check that it has propagated:

```bash
export SHOP_DOMAIN=shop.example.com
dig +short A "$SHOP_DOMAIN"
```

### 2. Configuration and installation

```bash
ansible-galaxy collection install -r ansible/requirements.yml
ansible-vault create ansible/inventory/group_vars/all/vault.yml
ansible -i ansible/inventory/aws.yml web_servers -m ansible.builtin.ping --ask-vault-pass
ansible-playbook -i ansible/inventory/aws.yml ansible/site.yml --ask-vault-pass
```

The vault (template: [ansible/vault.yml.example](ansible/vault.yml.example)) holds:

- `vault_prestashop_db_password`, for the application SQL account;
- `vault_prestashop_admin_password`, for the back office, distinct from the first one;
- `vault_prestashop_admin_email`, the back-office login;
- `vault_prestashop_admin_dir`, the renamed back-office directory.

The playbook runs these steps:

1. Server preparation: Apache, PHP 8.3 and its extensions, then `php -m` and `apachectl configtest` checks.
2. Wait for RDS port 3306 from EC2.
3. `rds_bootstrap`:
   - reads the master secret through Secrets Manager, from the controller;
   - creates `prestashop_user` with `caching_sha2_password`, privileges limited to `prestashop_db` and connections accepted from the web subnet only;
   - runs `SELECT 1` with that account;
   - connects over TLS, verified against the RDS certificate authority.
4. `tls`:
   - checks that the domain has a single A record pointing to the Elastic IP and no AAAA record;
   - gets a Let's Encrypt certificate in webroot mode, while port 80 serves only the ACME directory and a waiting page;
   - after the installation, redirects HTTP to HTTPS, installs a deploy hook that reloads Apache and runs `certbot renew --dry-run`.

   `tls_acme_staging: true` uses the Let's Encrypt staging CA to test this flow. That certificate is not trusted, so the HTTPS checks will fail.
5. PrestaShop installation, detailed in the next section.

### 3. Verification

```bash
curl --silent --show-error --head "http://$SHOP_DOMAIN/"
curl --fail --silent --show-error --location --max-redirs 5 \
  --output /dev/null --write-out '%{http_code} %{url_effective}\n' "https://$SHOP_DOMAIN/"

# Repeatability: second run, then a plan with no changes
ansible-playbook -i ansible/inventory/aws.yml ansible/site.yml --ask-vault-pass
terraform -chdir=infra plan -detailed-exitcode
```

| Check | Success criterion |
| --- | --- |
| Terraform | `plan -detailed-exitcode` returns `0` |
| Ansible | `failed=0`, `unreachable=0`, `changed=0` on the second run |
| HTTPS | Redirect to HTTPS, certificate trusted without `-k`, final `200` response |
| Store | Edited product kept after the rerun, cart working |
| Database | Public access disabled, port 3306 limited to `sg-web` |
| Monitoring | CloudWatch metrics populated for EC2 and RDS |

The full test and recording scenario is in [docs/demo.md](docs/demo.md).

## PrestaShop installation

- **Version:** PrestaShop **9.2.1**, which supports PHP 8.1 to 8.5.
- **Source:** since version 9, the official archives are no longer published on GitHub. The role downloads a pinned archive from the prestashop.com distribution server.
- **Checksum:** PrestaShop publishes no official checksum. The SHA-256 below was computed on 2026-12-12, when the version was chosen. The role checks it on every download.

| Setting | Value |
| --- | --- |
| Archive | `prestashop_edition_classic_version_9.2.1-6.1.zip` |
| SHA-256 | `eb9d701e11baa5bf13f7afbd9179ef8653d6a99e50713cbf4ba85b73910c289b` |

The archive contains another archive, `prestashop.zip`, so it is extracted in two passes, outside the web root. The installation then runs through the CLI with `--db_create=0` and `--db_clear=0`.

Before doing anything, the playbook checks both the local configuration and the state of the database. This way, a rerun cannot reinstall the store by accident:

| Local configuration | Database state | Action |
| --- | --- | --- |
| Missing | Empty schema | Install once |
| Present | PrestaShop tables present | Keep the store and run the checks |
| Missing | Tables present | Stop: restore the configuration and files |
| Present | Schema empty or unreachable | Stop: investigate the connection or the restore |

After the installation, the playbook:

- removes the `install/` directory and the archives;
- protects `app/config/parameters.php`;
- limits write access to the directories that need it.

The web installer is never exposed publicly.

## Security and secrets

- **Version control:** no secrets are committed. Terraform state, `*.tfvars` files, the generated inventory, the vault file and keys are excluded by [.gitignore](.gitignore).
- **Database accounts:** the RDS master account stays in Secrets Manager. The store uses a least-privilege application account.
- **Ansible output:** sensitive tasks use `no_log: true`, and templates that contain secrets do not show diffs.
- **SSH:** host keys are verified. The instance fingerprint is checked through AWS before it is added to `known_hosts` (`aws ec2 get-console-output --instance-id <id> --latest`).
- **Screenshots:** published screenshots show no passwords, Terraform state or account IDs.

## Cleanup

An RDS backup covers the database only. Media, modules and store configuration live on the EBS volume. Back them up before deleting anything if the store will be reused.

RDS deletion protection is enabled by default. Turn it off with a separate `apply` (`db_deletion_protection = false`) before cleanup.

```bash
aws sts get-caller-identity
terraform -chdir=infra plan -destroy -out=cleanup.tfplan
terraform -chdir=infra show cleanup.tfplan
# Destructive action, only after reviewing the plan:
terraform -chdir=infra apply cleanup.tfplan
```

Remove the DNS record before releasing the IP address. Then check in the AWS console that no volumes, snapshots, secrets or dashboards are left.

## References

- [PrestaShop 9 system requirements](https://devdocs.prestashop-project.org/9/basics/installation/system-requirements/) · [CLI installation](https://devdocs.prestashop-project.org/9/basics/installation/advanced/install-from-cli/)
- [Amazon RDS in a VPC](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_VPC.WorkingWithRDSInstanceinaVPC.html) · [RDS and Secrets Manager](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-secrets-manager.html) · [SSL/TLS with RDS](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/UsingWithRDS.SSL.html)
- [Terraform `aws_db_instance`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/db_instance) · [Sensitive data](https://developer.hashicorp.com/terraform/language/manage-sensitive-data)
- [Ansible Vault](https://docs.ansible.com/projects/ansible/latest/vault_guide/vault.html) · [Secrets Manager lookup](https://docs.ansible.com/projects/ansible/latest/collections/amazon/aws/secretsmanager_secret_lookup.html)
- [Let's Encrypt challenge types](https://letsencrypt.org/docs/challenge-types/)

# Demo scenario

This page lists the test steps, the evidence to keep and the script of the 75-second video.

Group the paid AWS tests and the recording into a single session, then follow the [cleanup procedure](../README.md#cleanup).

> **Status:** scenario to be recorded. Publish only the results actually observed. If the second run still changes resources, keep its real recap.

## Before recording

- [ ] Run `terraform plan` and keep the summary: with a single HTTPS source range, it should add 26 resources and show no secret.
- [ ] Check that the DNS A record points to the Elastic IP, and that no AAAA record exists.
- [ ] Run the playbook once. The store must answer over HTTPS, and `/install/` must not show the installer.
- [ ] In the back office, rename a demo product to **Maillot Démo 01** and set its price to **€29.90**.
- [ ] Open the CloudWatch dashboard a few minutes before filming, so that the first data points are visible.
- [ ] Close every tab or terminal that shows a password, the vault, Terraform state or an account ID.

## Checks to capture

| Check | Command or place | Expected result |
| --- | --- | --- |
| Terraform is up to date | `terraform -chdir=infra plan -detailed-exitcode` | Exit code `0` |
| Second Ansible run | `ansible-playbook -i ansible/inventory/aws.yml ansible/site.yml --ask-vault-pass` | `failed=0`, `unreachable=0`, target `changed=0` |
| HTTP redirect | `curl --silent --show-error --head "http://$SHOP_DOMAIN/"` | `301` to `https://` |
| HTTPS | `curl --fail --silent --show-error --location --output /dev/null --write-out '%{http_code} %{url_effective}\n' "https://$SHOP_DOMAIN/"` | `200` on the right domain, no `-k` |
| Installer | `https://$SHOP_DOMAIN/install/` | `403` or `404` |
| Store | Private browser window | Product name and price kept after the rerun. Two shirts give a €59.80 subtotal, excluding shipping and discounts |
| Database | RDS console | Publicly accessible: **No**. Port 3306 limited to `sg-web` |
| Monitoring | CloudWatch dashboard | EC2 `CPUUtilization` and `StatusCheckFailed`, RDS `DatabaseConnections` and `FreeStorageSpace` populated |

Save screenshots in [screenshots/](screenshots/). Check each one before committing it.

## 75-second video

**Working title:** *From two local VMs to an online store on AWS with Terraform and Ansible*

| Time | Shot |
| --- | --- |
| 0–8 s | Open the store and add the shirt to the cart, to show the result straight away. |
| 8–18 s | Move from the two-VM diagram to the EC2 + RDS diagram. |
| 18–30 s | Show the Terraform summary, the EC2 instance and the private RDS status. |
| 30–45 s | Show the PrestaShop role, the MySQL check and the end of the playbook. |
| 45–60 s | Show the second run and the customized product, still present. |
| 60–75 s | Show the cart with two items, the CloudWatch metrics and the GitHub link. |

## Never show

- Passwords, the vault content or `ansible-vault view`.
- The Terraform state, `terraform.tfvars` or the generated `ansible/inventory/aws.yml`.
- The AWS account ID, access keys or the master secret value.
- The renamed back-office URL.

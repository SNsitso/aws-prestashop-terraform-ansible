# Ansible role: prestashop

Installs Apache and PHP 8.3 on Ubuntu 24.04. Then deploys PrestaShop 9 through its CLI installer, connected to a remote MySQL database (Amazon RDS).

This role was originally written for the Vagrant lab [Reference-Ansible-project](https://github.com/SNsitso/Reference-Ansible-project) (PrestaShop 8.1.2, PHP 7.4, web wizard). It was then adapted for AWS.

## Structure

| File | Purpose |
| --- | --- |
| `tasks/prepare.yml` | Packages, PHP and Apache checks, archive download and staging |
| `tasks/install.yml` | State detection, CLI install, hardening, HTTPS virtual host, checks |
| `tasks/main.yml` | Runs both parts in order, for standalone use |
| `templates/php.ini.j2` | PHP drop-in for Apache and CLI (`99-prestashop.ini`) |
| `templates/prestashop.conf.j2` | HTTPS virtual host (port 443) |
| `handlers/main.yml` | `Restart Apache`, `Reload Apache` |

In this project, `site.yml` calls `prepare` and `install` separately. The application SQL account (`rds_bootstrap` role) and the TLS certificate (`tls` role) are created in between.

## How it works

### Preparation

1. Installs Apache, `mysql-client`, `python3-pymysql`, PHP 8.3 and its extensions. All come from the Ubuntu packages, so no PPA is needed.
2. Enables the Apache modules `rewrite`, `headers` and `ssl`.
3. Applies `memory_limit = 512M` and the other PHP limits to both Apache and CLI.
4. Checks the result: the PHP version, the required extensions (`php -m`) and `apachectl configtest`.
5. Downloads the pinned archive to `/opt/prestashop/<release>`, outside the web root. The SHA-256 is verified on every download.
6. Extracts only the inner `prestashop.zip` from that archive. The outer `index.php` web installer is never extracted.

### Installation

The role checks both the local configuration and the database state before doing anything:

| `app/config/parameters.php` | Database | Action |
| --- | --- | --- |
| Missing | Empty schema | Install once |
| Present | `ps_configuration` present | Keep the store, run checks |
| Missing | Tables present | Stop: restore config and files |
| Present | Empty, incomplete or unreachable | Stop: diagnose |

On a fresh install, the role:

1. extracts the application into `prestashop_install_dir`, which Apache does not serve yet;
2. runs `php install/index_cli.php` as `www-data`, with `--db_create=0` and `--db_clear=0` (the CLI default is `db_clear=1`);
3. removes `install/` and renames `admin/` to `prestashop_admin_dir`;
4. changes permissions once: the code becomes `root:www-data`, read-only for the web server, and only `prestashop_writable_dirs` stay writable.

On every run, the role then:

- ensures `install/` is absent;
- sets `parameters.php` to `0440`;
- tests the application account with `SELECT DATABASE()`;
- deploys and enables the HTTPS virtual host;
- checks that `/` answers `200` and `/install/` answers `403` or `404`.

## Variables

### Required (no default: provide them through Vault or the inventory)

| Variable | Description |
| --- | --- |
| `prestashop_db_password` | Application MySQL account password |
| `prestashop_admin_password` | Back-office password |
| `prestashop_db_host` | RDS endpoint address |
| `prestashop_domain` | Store DNS name, without protocol |

### Main defaults

| Variable | Default | Description |
| --- | --- | --- |
| `prestashop_version` / `prestashop_release` | `9.2.1` / `9.2.1-6.1` | Pinned release |
| `prestashop_download_checksum` | `sha256:eb9d70…289b` | Archive SHA-256 |
| `prestashop_install_dir` | `/var/www/prestashop` | Application directory |
| `prestashop_staging_dir` | `/opt/prestashop/<release>` | Archives, outside the web root |
| `prestashop_db_name` / `prestashop_db_user` | `prestashop_db` / `prestashop_user` | Schema and account |
| `prestashop_db_prefix` | `ps_` | Table prefix |
| `prestashop_admin_dir` | `admin-demo` | Renamed back-office folder (override it) |
| `prestashop_backoffice_allowed_cidrs` | `[]` | Allowed back-office sources (empty: denied) |
| `prestashop_language` / `prestashop_country` | `fr` / `fr` | Store locale |
| `prestashop_fixtures` | `true` | Demo catalog |
| `php_version` | `8.3` | PHP from Ubuntu packages |
| `php_memory_limit` | `512M` | Apache and CLI |
| `rds_ca_bundle_path` | `/etc/ssl/certs/rds-global-bundle.pem` | CA bundle for Ansible's TLS checks |
| `tls_cert_file` / `tls_key_file` | Let's Encrypt `live/<domain>/` paths | Certificate files |

See [defaults/main.yml](defaults/main.yml) for the full list.

## Database encryption

PrestaShop 9.2.1 has no TLS option for its own MySQL connection: neither `classes/db/DbPDO.php` nor `app/config/doctrine.yml` exposes one. The store therefore connects to RDS without TLS, over private subnets in the same VPC. Ansible's own SQL checks run with `--ssl-mode=VERIFY_IDENTITY`, verified against the RDS CA.

## Security notes

- Secrets go through `MYSQL_PWD` (never in argv) and all tasks that handle them use `no_log: true`.
- The installer CLI takes passwords as arguments, so they are briefly visible to other local processes. The instance is dedicated to the lab.
- The back office is reachable only from `prestashop_backoffice_allowed_cidrs`.

## Troubleshooting

| Symptom | First check |
| --- | --- |
| "cannot query" the database | RDS state, `sg-db` rule, account privileges, CA bundle path |
| "tables found … parameters.php is missing" | A previous install or restore is incomplete. Restore files and config together |
| HTTP check fails on `/` | `apache_prestashop_error_log`, certificate paths, `apachectl -S` |
| Changes on every run | Look for recursive permissions or extraction tasks running outside the install block |

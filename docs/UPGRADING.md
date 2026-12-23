# Upgrading NinerLog

## Pulling Latest Images

```bash
# Pull newest images
docker compose pull

# Restart with new images (zero-downtime for stateless services)
docker compose up -d
```

## Pinning Versions

By default, the compose file uses `:latest` tags. To pin to a specific version:

```yaml
# docker-compose.override.yml
services:
  api:
    image: ghcr.io/fjaeckel/ninerlog-api:v1.2.0
  frontend:
    image: ghcr.io/fjaeckel/ninerlog-frontend:v1.2.0
```

Then:

```bash
docker compose up -d
```

## Database Migrations

The API container runs database migrations automatically on startup. No manual migration step is needed.

If a migration fails, the API will not start. Check the logs:

```bash
docker compose logs api
```

## Rollback

To roll back to a previous version:

```bash
# Stop
docker compose down

# Pin the older version in docker-compose.override.yml, then:
docker compose up -d
```

> **Note**: Database migrations are forward-only. Rolling back the application version may require manual database changes if the newer version added schema changes.

## Backup Before Upgrading

```bash
# Take a backup into the backup directory
docker compose exec db-backup db-backup.sh once
```

To restore, see [Restoring from Backup](BACKUPS.md#restoring-from-backup).

## Version Notes

### Database backups: encryption and failure reporting

The backup container is built locally, so `docker compose pull` does not update
it. After pulling this repository, run:

```bash
docker compose up -d --build db-backup
```

- Set `BACKUP_AGE_RECIPIENT` to encrypt backups. See
  [Encrypting Backups](BACKUPS.md#encrypting-backups).
- New backup files are readable by root only (`chmod 600 backups/ninerlog_*` does
  the same for existing ones). If a non-root job copies them
  off-site, run it as root.
- Encrypted files end in `.sql.gz.age`. Adjust any off-site job that filters on
  `*.sql.gz`.
- The container is reported as `unhealthy` while the last backup has failed.

### Two-factor secrets encrypted at rest

From this release the API refuses to start unless `TOTP_ENCRYPTION_KEY` is set
(or `TOTP_ALLOW_PLAINTEXT=true` is set explicitly). Before pulling it:

```bash
echo "TOTP_ENCRYPTION_KEY=$(openssl rand -base64 32)" >> .env
```

Store a copy of the key somewhere other than the server and its database backups.

On the first start with the key, the API encrypts every two-factor secret already
stored. The secrets themselves do not change: users' authenticator apps keep
working and nobody has to set up two-factor sign-in again. The admin console's
configuration page reports how many secrets are still unencrypted; it should read
0 after the first start.

Once secrets are encrypted:

- never change or remove the key, and keep it with any database backup you may
  restore — without it, users with two-factor sign-in need a recovery code or an
  admin reset to get back in;
- rolling the API back to an older version needs the same key set;
- `TOTP_ALLOW_PLAINTEXT=true` no longer starts the API without the key: it
  refuses to start while any encrypted secret is stored.

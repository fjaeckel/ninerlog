# Database Backups

NinerLog includes an automated backup service that continuously dumps the PostgreSQL database into compressed files.

> Looking for the per-user "Cloud backups" feature that uploads each
> user's logbook to their own S3 bucket? See [CLOUD_BACKUPS.md](CLOUD_BACKUPS.md).

## How It Works

The `db-backup` container runs alongside the other services and:

1. Waits for PostgreSQL to be healthy
2. Runs `pg_dump` on a configurable schedule (default: every 6 hours)
3. Compresses the dump with gzip (level 9)
4. Encrypts the result, when `BACKUP_AGE_RECIPIENT` is set
5. Writes the file to the backup directory as `ninerlog_YYYYMMDD_HHMMSSZ.sql.gz`, or `.sql.gz.age` when encrypted
6. Prunes old backups beyond the retention count

A file appears under its final name only once the dump has finished successfully. After a failed backup nothing is pruned, and the container is reported as `unhealthy` until a backup succeeds.

## Configuration

| Variable | Default | Description |
|----------|---------|-------------|
| `BACKUP_PATH` | `./backups` | Host directory where backups are written |
| `BACKUP_INTERVAL` | `21600` | Seconds between backups (21600 = 6 hours) |
| `BACKUP_RETENTION` | `30` | Number of backup files to keep |
| `BACKUP_AGE_RECIPIENT` | _(empty)_ | [age](https://age-encryption.org) public key to encrypt backups to |

Add these to your `.env` file to customize:

```bash
# Backup every 12 hours, keep 14 backups (7 days)
BACKUP_INTERVAL=43200
BACKUP_RETENTION=14
BACKUP_PATH=/mnt/backups/ninerlog
```

## Encrypting Backups

A database dump contains every user's data, so encrypt it. NinerLog uses [age](https://age-encryption.org) with a key pair: the server only holds the public key and can write backups but not read them.

1. **On your own computer, not the server**, install age and create a key pair:

   ```bash
   age-keygen -o ninerlog-backup.key
   # Public key: age1...
   ```

2. Store `ninerlog-backup.key` in at least two safe places, such as a password manager and an offline copy. **Without it the encrypted backups cannot be restored.**

3. On the server, add the public key to `.env`:

   ```bash
   BACKUP_AGE_RECIPIENT=age1...
   ```

4. Rebuild and restart the backup container:

   ```bash
   docker compose up -d --build db-backup
   ```

5. Take a backup and test that you can decrypt it on your own computer:

   ```bash
   docker compose exec db-backup db-backup.sh once
   # copy the newest file to your computer, then:
   age -d -i ninerlog-backup.key ninerlog_20260423_060000Z.sql.gz.age | gunzip | tail
   # the output includes "PostgreSQL database dump complete"
   ```

Backups taken before this stay unencrypted, here and wherever you copied them. Delete them once you have tested an encrypted one, or encrypt them with `age -r age1... -o <file>.age <file>`. They count towards the retention limit until then.

Leaving `BACKUP_AGE_RECIPIENT` empty keeps backups unencrypted and logs a warning on every run.

## Checking Backup Status

```bash
# "unhealthy" means that the last backup failed
docker compose ps db-backup

# View backup logs
docker logs ninerlog-db-backup

# List existing backups
ls -lh backups/
```

## Restoring from Backup

```bash
# 1. Stop the API so no writes occur during restore
docker compose stop api

# 2a. Encrypted backup: run this where the private key is, over SSH
age -d -i ninerlog-backup.key ninerlog_20260423_060000Z.sql.gz.age | gunzip | \
  ssh user@server 'cd /path/to/ninerlog && docker compose exec -T postgres psql -U ninerlog -d ninerlog'

# 2b. Unencrypted backup
gunzip -c backups/ninerlog_20260423_060000Z.sql.gz | \
  docker compose exec -T postgres psql -U ninerlog -d ninerlog

# 3. Restart the API
docker compose start api
```

## Shipping Backups Off-Site

The backup directory is a standard host-mounted path. The files are readable by root only, so run the sync as root. Use any file-sync tool to ship backups to a remote location:

```bash
# rsync to a remote server
rsync -az ./backups/ user@backup-host:/backups/ninerlog/

# rclone to S3-compatible storage
rclone sync ./backups/ remote:ninerlog-backups/
```

Consider setting up a cron job on the host to run the sync periodically.

## Manual Backup

To trigger a one-off backup outside the schedule:

```bash
docker compose exec db-backup db-backup.sh once
```

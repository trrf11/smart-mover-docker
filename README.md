# Smart Mover Docker

A Docker-based web application for Unraid that intelligently moves watched media from cache to array based on Jellyfin playback status.

## Features

- **Web UI Dashboard**: Live cache usage display with threshold alerts and next scheduled run time
- **Cache Browser**: Browse cache drive contents with sortable columns (name, size, items)
- **Settings Management**: Configure all options via web interface
- **Manual & Scheduled Runs**: On-demand execution with cron-based scheduling
- **Smart Move Logic**:
  - Movies: Moves entire folder (video + subtitles + extras)
  - TV Shows: Moves episode files + matching subtitles
  - Orphaned subtitles: Subtitles downloaded after the video was already moved (so they land on cache) are moved next to the video on the array
- **Parity-Aware**: Skips runs while an Unraid parity check, sync or rebuild is running, and stops cleanly between files if one starts mid-run
- **Dry-Run Mode**: Preview changes before executing
- **Run History**: Paginated log of past runs with expandable per-run log details (last 100 runs)
- **Logging**: Configurable log levels with web viewer, copy-to-clipboard, and download
- **Version Display**: Version shown in UI header for easy debugging

## Quick Start

### Docker CLI

```bash
docker run -d \
  --name smart-mover \
  -p 9898:9898 \
  -v /mnt/cache:/mnt/cache:rw \
  -v /mnt/disk1:/mnt/disk1:rw \
  -v /mnt/user/appdata/smart-mover:/config \
  -v /var/run:/host-run:ro \
  -e PUID=99 \
  -e PGID=100 \
  -e TZ=America/New_York \
  trrf/smart-mover:latest
```

### Docker Compose

```yaml
version: "3.8"
services:
  smart-mover:
    image: trrf/smart-mover:latest
    container_name: smart-mover
    ports:
      - "9898:9898"
    volumes:
      - /mnt/cache:/mnt/cache:rw
      - /mnt/disk1:/mnt/disk1:rw
      - /mnt/user/appdata/smart-mover:/config
      - /var/run:/host-run:ro  # lets Smart Mover detect the Unraid mover
    environment:
      - PUID=99
      - PGID=100
      - TZ=America/New_York
    restart: unless-stopped
```

### Unraid Community Applications

Search for "Smart Mover" in the Community Applications tab.

If you added the container by hand (or the icon is missing in the Docker tab), edit the container, switch on **Advanced View** and set **Icon URL** to:

```
https://raw.githubusercontent.com/trrf11/smart-mover-docker/main/icon.png
```

## Configuration

Access the web UI at `http://your-server:9898` and navigate to Settings.

### Required Settings

| Setting | Description |
|---------|-------------|
| Jellyfin URL | Your Jellyfin server URL (e.g., `http://192.168.1.60:8096`) |
| Jellyfin API Key | API key from Jellyfin Admin Dashboard |
| User IDs | Space-separated Jellyfin user IDs to check for playback |
| Cache Drive | Path to cache drive (e.g., `/mnt/cache`) |
| Array Path | Destination path on array (e.g., `/mnt/disk1`) |

### Optional Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `IGNORE_PARITY_CHECK` | `false` | Set to `true` only if you're **not** on an Unraid array. Disables the parity check guard (see [Safety Features](#safety-features)). |

### Finding Jellyfin User IDs

There are several ways to find Jellyfin user IDs:

#### Method 1: Admin Dashboard URL

1. Log into Jellyfin as an administrator
2. Go to **Dashboard** → **Users**
3. Click on the user you want to track
4. Look at the URL in your browser - it contains the user ID:
   ```
   http://your-jellyfin:8096/web/index.html#!/useredit.html?userId=a1b2c3d4e5f6g7h8
   ```
   The user ID is the value after `userId=` (e.g., `a1b2c3d4e5f6g7h8`)

#### Method 2: Jellyfin API

Use curl to query the Jellyfin API directly:

```bash
# List all users (requires API key)
curl -s -H 'Authorization: MediaBrowser Token="YOUR_API_KEY"' \
  "http://your-jellyfin:8096/Users" | jq '.[] | {Name: .Name, Id: .Id}'
```

Example output:
```json
{
  "Name": "admin",
  "Id": "a1b2c3d4e5f6g7h8"
}
{
  "Name": "family",
  "Id": "i9j0k1l2m3n4o5p6"
}
```

#### Method 3: Browser Developer Tools

1. Log into Jellyfin
2. Open browser Developer Tools (F12)
3. Go to **Network** tab
4. Navigate around Jellyfin (play something, browse library)
5. Look for API requests - many include `userId` parameter

#### Multiple Users

To track multiple users, separate their IDs with spaces in the settings:
```
a1b2c3d4e5f6g7h8 i9j0k1l2m3n4o5p6
```

### Creating a Jellyfin API Key

1. Log into Jellyfin as an administrator
2. Go to **Dashboard** → **API Keys**
3. Click **+** to create a new key
4. Enter a name like "Smart Mover"
5. Copy the generated key (it won't be shown again)

Smart Mover sends the key as `Authorization: MediaBrowser Token="..."`. This is required from Jellyfin 12 onwards, which disabled the older `X-MediaBrowser-Token` / `X-Emby-Token` headers and `?api_key=` parameter. Versions before 1.8.2 used the old header and fail against Jellyfin 12 with `Environment validation failed`.

## Volume Mappings

| Container Path | Host Path | Description |
|----------------|-----------|-------------|
| `/mnt/cache` | `/mnt/cache` | Cache drive (read/write) |
| `/mnt/disk1` | `/mnt/disk1` | Array destination |
| `/config` | `/mnt/user/appdata/smart-mover` | App config and logs |

## Path Translation

If your Jellyfin container sees media at a different path than your Unraid server, you need to configure path translation.

### Example Setup

| System | Path |
|--------|------|
| Jellyfin sees | `/media/movies/The Matrix (1999)/` |
| Unraid actual | `/mnt/cache/media/movies/The Matrix (1999)/` |

### Configuration

In Settings, configure:
- **Jellyfin Path Prefix**: `/media` (what Jellyfin reports)
- **Local Path Prefix**: `/mnt/cache/media` (actual Unraid path)

The script will translate paths automatically:
```
Jellyfin reports: /media/movies/The Matrix (1999)/movie.mkv
Translated to:    /mnt/cache/media/movies/The Matrix (1999)/movie.mkv
```

## How It Works

### Move Logic

Each run goes through these steps in order. The cheap local checks come first, so a run that's going to skip anyway never touches Jellyfin or the array.

1. **Check paths** - Cache and array paths must exist
2. **Check Unraid mover** - Skips the run if Unraid's own mover is running
3. **Check parity** - Skips the run if a parity check, sync or rebuild is running (or if parity status can't be read)
4. **Check cache usage** - Stops here if cache is below the configured threshold
5. **Connect to Jellyfin** - Validates the URL, API key and user IDs
6. **Query Jellyfin** - Gets list of played items for configured users
7. **Filter watched content** - Identifies fully watched movies and TV episodes still on cache
8. **Move files** (parity is re-checked before every file):
   - **Movies**: Entire folder including video, subtitles, artwork, and extras
   - **TV Episodes**: Episode file + matching subtitle files (same S##E## pattern)
   - **Orphaned subtitles**: Subtitles on cache whose video is already on the array

### What Gets Moved

| Content Type | What Moves |
|--------------|------------|
| Movies | Entire movie folder (video, subs, artwork, NFO, extras) |
| TV Episodes | Episode file + matching `.srt`, `.ass`, `.sub` files |

### Safety Features

- **Dry-run mode** (default): Shows what would be moved without making changes
- **Verification**: Uses rsync with checksum verification
- **Cleanup**: Only removes source files after successful transfer
- **Unraid mover**: Never runs at the same time as Unraid's own mover
- **Parity guard**: Writing to the array during a parity check is safe for your data, but it slows both jobs down heavily, and during a disk rebuild it adds load while the array has no spare parity. So Smart Mover:
  - **Skips the run** if a parity check, sync or rebuild is running at start
  - **Stops between files** if one starts mid-run. The file being copied finishes first, nothing is left half-moved, and the remaining items move on the next run
  - **Fails safe**: if it can't read the parity status, it skips the run instead of assuming it's idle
  - Detection reads `mdResyncPos` from `/proc/mdstat`, which is visible inside the container without extra mounts
- **Logging**: All operations are logged for audit trail. Parity decisions are prefixed with `PARITY:`, for example:
  ```
  PARITY: Parity check/sync is running (83% done), skipping this run
  PARITY: Parity check started during this run (2% done), stopping before next file
  PARITY: STOPPED EARLY at 3 of 12 items - parity check started mid-run
  ```

## Troubleshooting

### Common Issues

**Cache usage not displaying:**
- Verify cache drive path is correctly mapped
- Check container logs for errors

**`Environment validation failed` / `Failed to connect to Jellyfin server`:**
- On Jellyfin 12+, update Smart Mover to 1.8.2 or later (see [Creating a Jellyfin API Key](#creating-a-jellyfin-api-key))
- Test the key from the Unraid terminal; you should get `200`:
  ```bash
  curl -s -o /dev/null -w "%{http_code}\n" -H 'Authorization: MediaBrowser Token="YOUR_API_KEY"' http://your-jellyfin:8096/System/Info
  ```
- `401` means the key is wrong or revoked; create a new one

**Files not moving:**
- Ensure dry-run mode is disabled
- Check the log for `PARITY:` lines; runs are skipped while a parity check is running
- `Skipped - Parity status unknown` means `/proc/mdstat` couldn't be read. On Unraid, check with `docker exec smart-mover grep mdResyncPos /proc/mdstat`. Not on Unraid? Set `IGNORE_PARITY_CHECK=true`
- Verify Jellyfin connection (use Test Connection button)
- Check that user IDs are correct

**Permission errors:**
- Verify PUID/PGID match your Unraid user
- Check volume mount permissions

## Versioning

The version lives in the `VERSION` file and is shown in the web UI header and the mover log.

- Every PR that changes the app must bump it: `tools/bump-version.sh patch|minor|major`. A PR check enforces this.
- Merging to `main` publishes `trrf/smart-mover:latest` and `trrf/smart-mover:X.Y.Z`, and creates the `vX.Y.Z` tag and GitHub release.

## License

MIT License

## Credits

Based on the [unraid-smart-mover](https://github.com/trrf11/unraid-smart-mover) bash script.

# The apt repository

The repository is a folder of static files.  Any web server can serve it; the box only needs
HTTP access to it.

## Make it

```
./build.sh
repo/make-repo.sh          # adds out/debs to repo/public, keeps the 3 newest versions (KEEP=3)
```

On the first run it makes a signing key (ed25519, no passphrase) in `repo/keys/`.  **Back it up
and keep it private**: with a new key every box needs the new public key.  The public key is
`repo/public/wd-monarch.asc`.

Layout of `repo/public`:

```
index.html              how to use it
wd-monarch.asc          public signing key
dists/stable/InRelease  signed index (Release, Release.gpg too)
dists/stable/main/binary-arm64/Packages{,.gz,.xz}
pool/main/*.deb
```

## Serve it from TrueNAS SCALE

1. **Storage**: create a dataset, for example `tank/apt`, and in it a folder `wd-monarch`.  Share
   it over SMB or NFS to your PC, or allow SSH (rsync) access.
2. **Copy** the repository there from the PC:

   ```
   repo/publish.sh /run/media/you/apt/wd-monarch             # a mounted share
   repo/publish.sh admin@nas.local:/mnt/tank/apt/wd-monarch  # or over SSH
   ```

   Files must be readable by others (`publish.sh` sets that); nginx in the container reads them
   as its own user.
3. **Web server**: Apps → Discover Apps → Custom App → *Install via YAML*, name it
   `wd-monarch-apt`, and paste [`repo/nas/compose.yaml`](../repo/nas/compose.yaml) with the
   dataset path changed.  It runs the official `nginx:stable-alpine` image, serves the folder
   read-only on port 8080, and starts with the NAS.
4. Check from the PC: `curl http://nas.local:8080/dists/stable/InRelease`.

Without the app, any web server works (Apache, Caddy, `python3 -m http.server`); on a NAS with
a built-in web server, put the folder in its document root.

## Use it on the box

```
curl -fsSLO http://nas.local:8080/setup-client.sh   # or copy repo/setup-client.sh over
sudo sh setup-client.sh http://nas.local:8080
```

`setup-client.sh` installs the key to `/etc/apt/keyrings/wd-monarch.asc`, writes
`/etc/apt/sources.list.d/wd-monarch.sources`, and installs `linux-image-wd-monarch`,
`u-boot-wd-monarch` and `wd-monarch-tools`.  (`make-image.sh` with `REPO_URL` puts the same
settings into new stick images.)  By hand:

```
Types: deb
URIs: http://nas.local:8080
Suites: stable
Components: main
Architectures: arm64
Signed-By: /etc/apt/keyrings/wd-monarch.asc
```

## Release routine

```
./build.sh && repo/make-repo.sh && repo/publish.sh admin@nas.local:/mnt/tank/apt/wd-monarch
```

then `sudo apt update && sudo apt upgrade` on the box, and `sudo wd-update-uboot` if U-Boot
changed.  A cron job or systemd timer on the PC can run the first line weekly; `build.sh`
skips versions that are already in `out/debs`, so it only builds when kernel.org or U-Boot has a new release.

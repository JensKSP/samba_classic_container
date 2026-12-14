# Samba Classic Container

**Map a Synology folder as a drive on a DOS PC.** Copy a program to the NAS,
then open it on a machine like an IBM 5160 running Microsoft Network Client
for MS-DOS. The container runs a separate Samba server with its own network
address, so the NAS can keep its usual SMB settings.

[Setup manual](docs/manual.md) · [DSM template](SambaCC.json) ·
[Connect from DOS](docs/manual.md#map-the-drive-in-dos) ·
[Troubleshooting](docs/manual.md#troubleshooting)

```text
MS-DOS PC                 SambaCC                    Synology NAS
Z:\HELLO.TXT    ──SMB──▶  \\SAMBACC\CC    ──mount──▶  CC/HELLO.TXT
                          /shares/CC
```

> [!WARNING]
> Use a dedicated, isolated retro network and a disposable transfer folder.
> The template permits legacy SMB dialects and authentication and sets
> `server signing = no`. Keep it off the internet and your main LAN. A
> separate IP address alone provides no isolation.

## How it works

- The [Dockerfile](Dockerfile) starts with
  [ServerContainers/samba](https://github.com/ServerContainers/samba).
  A [runit service](nmbd/run) starts `nmbd` for NetBIOS name and browsing
  services. Samba's `smbd` handles file access.
- Docker **macvlan** gives the container its own address on the retro
  network. The DOS client looks for the name `SAMBACC`.
- The [Synology DSM template](SambaCC.json) maps one folder to `/shares/CC`
  and publishes it as `CC`. The share requires the user `bridge`. The
  template ships disabled, without a password or account record.

## Get started

Build the image on the NAS or a Docker host with the same CPU architecture.

```sh
git clone https://github.com/JensKSP/samba_classic_container.git
cd samba_classic_container
docker build -t samba_classic:latest .
```

Follow the [setup manual](docs/manual.md) to reserve addresses, create a
private account configuration and import the container. Once the server is
running, sign in to the DOS network client as `bridge` and map a free drive.

```bat
NET USE Z: \\SAMBACC\CC
DIR Z:\
```

**Compatibility depends on the client and the Samba build.** The base image
tracks an unpinned tag. The [password helper](docs/manual.md#prepare-a-private-configuration)
in the tested image creates NT credentials. Clients limited to LAN Manager
authentication cannot use them. Check the [effective configuration](docs/manual.md#check-the-server)
and test a transfer from your DOS client before relying on a new build.

# Samba Classic setup manual

[Overview](../README.md) · [Network](#reserve-a-network-range) ·
[Account](#prepare-a-private-configuration) · [DSM](#import-into-dsm) ·
[DOS](#map-the-drive-in-dos) · [Troubleshooting](#troubleshooting)

This guide maps `Z:` on a DOS PC to a dedicated Synology shared folder
named `CC`. It uses Docker on the NAS, an isolated Ethernet segment and
a DOS network client configured for NetBIOS over TCP/IP, such as Microsoft
Network Client 2.0. Have administrator access to DSM and a NAS shell available.

## Plan the transfer folder

1. Use a separate switch or restricted VLAN for the retro machines. Block
   access to the internet, NAS management services and your regular network
   from this segment. The example allows [legacy SMB](https://learn.microsoft.com/en-us/windows-server/storage/file-server/troubleshoot/detect-enable-and-disable-smbv1-v2-v3)
   and weak authentication. Keep the NAS's own SMB policy unchanged.
2. In DSM, create the shared folder `CC` and a dedicated, unprivileged user
   called `bridge`. Grant that user access only to the transfer folder.
   Start with copies of files you can replace. Put a short text file called
   `HELLO.TXT` in the folder for the first test.
3. In the NAS shell, run `id -u bridge`. Record the numeric user ID.
   The container's local account will use it when accessing files on the NAS.

The example allows writes. For a download-only share, grant read access in
DSM, set the volume binding's `type` to `ro` and set `read only = yes` in
`SAMBA_VOLUME_CONFIG_cc`. Keep `wide links` and `follow symlinks` off.
[Samba's wide links option](https://www.samba.org/samba/docs/4.23/man-html/smb.conf.5.html#WIDELINKS)
can let a link point outside the intended share.

## Reserve a network range

The container gets its own MAC and IP address. Your switch must allow
multiple MAC addresses on the NAS port. Use `ip link` and `ip route` on
the NAS to identify the interface connected to the isolated segment.
Check the actual subnet, gateway and DHCP reservations before creating
the network. The following addresses are examples.

| Setting | Example | What to check |
| --- | --- | --- |
| Retro subnet | `192.168.77.0/24` | The PC and the container share this segment. |
| Gateway | `192.168.77.120` | Use the segment's gateway with routing restrictions in place. |
| NAS address | `192.168.77.130` | Keep this address outside Docker's allocation pool. |
| Docker pool | `192.168.77.136/29` | Reserve the entire range from `.136` through `.143` outside DHCP and other static assignments. |
| Parent interface | `eth0` | Use the NAS interface for this segment. |
| Docker network | `localnetwork` | Match both network fields in the DSM template. |

Create the network once on the NAS. If `localnetwork` already exists,
inspect it first and reuse it only if its settings match.

```sh
sudo docker network create --driver macvlan \
  --subnet 192.168.77.0/24 --gateway 192.168.77.120 \
  --ip-range 192.168.77.136/29 -o parent=eth0 localnetwork
sudo docker network inspect localnetwork
```

[Docker's macvlan guide](https://docs.docker.com/engine/network/drivers/macvlan/)
explains why a packet sent directly from the NAS host may never reach
its own macvlan container. Use the DOS PC for the connection test.

## Build and transfer the image

Run these commands in the repository root on the NAS or a Docker host
with the same CPU architecture. Skip the build if you already followed
the [README](../README.md#get-started).

```sh
docker build -t samba_classic:latest .
docker run --rm --network none --entrypoint smbd samba_classic:latest --version
```

If you built elsewhere, export the image and transfer the resulting file
to the machine running your DSM browser.

```sh
docker save -o samba_classic.tar samba_classic:latest
```

In DSM's Docker package, choose **Image → Add → From File** and select
`samba_classic.tar`. Package names and import controls vary by DSM version.
Confirm that `samba_classic:latest` is available on the NAS.

## Prepare a private configuration

On the build host, make a private copy of [SambaCC.json](../SambaCC.json)
and run the image's interactive password helper. If you already have a
private copy, keep that file and skip the copy step. Reuse its account
record unless you intend to change the password.

**Check your client first.** Some early DOS clients can authenticate
only with LAN Manager (LM). The helper in the tested Samba 4.23.8 image
creates an NT password record without an LM hash. An LM-only client
cannot log in with that record, even when it can browse the server.
Check whether your DOS client supports NTLM before relying on this setup.

```sh
umask 077
cp -n SambaCC.json SambaCC.local.json
```

For a new account or a password change, run the following command.

```sh
docker run --rm -it --network none \
  --entrypoint /container/scripts/create-hash.sh samba_classic:latest
```

Enter `bridge` and a new password reserved for this share. Keep it
different from your DSM password. The helper prints an account record
beginning with `bridge:`. Treat the entire record as a secret.

Open **SambaCC.local.json** in a text editor. Find `env_variables`.
If `ACCOUNT_bridge` is missing, duplicate the `UID_bridge` object in
that array, separating the entries with a comma. Change the duplicate’s
`key` to `ACCOUNT_bridge`. Set the account’s `value` to the complete record,
including the final colon. **A partial record or placeholder can be
interpreted as a literal password.**

| Field | Set or verify |
| --- | --- |
| `UID_bridge` | Replace `1027` with the ID from `id -u bridge`. Keep the value quoted. |
| `GROUPS_bridge` | `users` refers to a group inside the container. Check actual NAS permissions separately. |
| `SAMBA_VOLUME_CONFIG_cc` | The share name `[CC]`, path `/shares/CC` and `valid users = bridge` must match your setup. Guest access is off. |
| `volume_bindings` | Select the DSM folder `/CC` as the source and `/shares/CC` as the container mount point. Verify the source in DSM before starting. |
| `SAMBA_CONF_WORKGROUP` | Match the client's workgroup. The sample uses `BOSTONSP`. |
| `SAMBA_GLOBAL_STANZA` | `SambaCC` must be unique on this segment. The sample requests WINS service and preferred master browser status. Check for an existing server before use. |
| `network[0].name` and `network_mode` | Both refer to `localnetwork`. |

Only the private copy should contain an account record. Keep it and any
DSM exports out of version control and shared folders. If you ever used
a credential from an older public example, replace it wherever you used it.
See the [upstream account and volume reference](https://github.com/ServerContainers/samba)
for additional users and shares.

## Import into DSM

1. Choose **Container → Settings → Import** in the Docker package and
   select `SambaCC.local.json`. The template sets `enabled` and
   `enable_restart_policy` to `false`. Keep automatic startup off while
   checking the configuration.
2. If your DSM version cannot import the export format, use its container
   creation interface to select the same image, network, volume and
   environment settings. Keep the image's entrypoint and command.
3. Verify that only the transfer folder is mounted. Use the macvlan
   address for clients. The template leaves `port_bindings` empty. Keep
   the container's UDP ports 137–138 and TCP ports 139 and 445 unpublished
   on the NAS host.
4. Select **SambaCC → Action → Start** and review the startup log.

## Check the server

Run these checks in the NAS shell.

```sh
sudo docker network inspect localnetwork
sudo docker exec SambaCC testparm -s
sudo docker exec SambaCC id bridge
sudo docker exec SambaCC ls -ln /shares/CC
```

Find `SambaCC` under the network's containers and record its assigned
address. It can change when recreated. Look for a `[CC]` section with
`path = /shares/CC` and `valid users = bridge`. Confirm that the UID matches
the one on the NAS and `HELLO.TXT` is visible in the mount.

### Understand the authentication settings

- Samba 4.23.8 defaults [`encrypt passwords`](https://www.samba.org/samba/docs/4.23/man-html/smb.conf.5.html#ENCRYPTPASSWORDS) to `yes`.
  The template omits the deprecated override. On an older private copy,
  remove `encrypt passwords = yes` from `SAMBA_GLOBAL_STANZA`.
- `ntlm auth = ntlmv1-permitted` spells out what Samba 4.23.8 calls the
  previous setting of `yes`. It allows NTLMv1 as well as NTLMv2.
- Expect a warning for [`lanman auth`](https://www.samba.org/samba/docs/4.23/man-html/smb.conf.5.html#LANMANAUTH).
  Samba has deprecated this option. The template retains it for existing
  LM-only setups with compatible account records. If your clients support
  NTLM, remove `lanman auth = yes` from your private copy. Samba 4.23.8
  then disables LM authentication by default.

### Verification scope

An isolated Docker test with Samba 4.23.8 checked the account helper,
UID mapping, share settings and container health. Using a disposable
account, `smbclient` copied a file both ways over loopback with default
negotiation and again with SMB1 (NT1). Both copies matched the original.
The NTLM-only configuration also passed `testparm` without deprecation
warnings.

These tests used no external network or NAS folders. Verify DSM import,
macvlan, NetBIOS discovery and authentication from your own DOS client
before relying on the share.

## Map the drive in DOS

Start the network client, log on as `bridge` with the share password and
choose an unused drive letter. Use the NetBIOS server name, since some
DOS clients require it even when you know the IP address.

```bat
NET USE Z: \\SAMBACC\CC
DIR Z:\
TYPE Z:\HELLO.TXT
```

The text should match the file you put on the NAS. For a writable share,
check that `RETURN.TXT` does not already exist, then copy the file back
under that name. Verify the new file in DSM.

```bat
COPY Z:\HELLO.TXT Z:\RETURN.TXT
```

To disconnect, switch to a local drive and release the mapping.

```bat
C:
NET USE Z: /DELETE
```

## Troubleshooting

| Symptom | Check |
| --- | --- |
| The server name is missing | Check the PC's TCP/IP setup, network segment and the `nmbd` process with `sudo docker top SambaCC`. Keep `NETBIOS_DISABLE` unset. |
| The NAS cannot ping the container | Test from another machine on the retro segment. Macvlan limits direct host communication. |
| Login fails | Check the exact username, the complete account record and the server log. Some clients require authentication methods unavailable in newer builds. Keep guest access off. |
| Login succeeds but files are missing | Compare the DSM folder, the container mount and the path in `[CC]`. Try a short DOS 8.3 filename. |
| Reading works but writes fail | Check the NAS ACL, numeric UID, volume mode and Samba's `read only` setting. |
| Settings are unchanged after restart | The upstream entrypoint writes the configuration during first initialization. Stop and recreate the container with your updated private settings, preserving the shared folder. |

To end a session, disconnect clients first and stop the container in DSM.
Keep a record of the working image version and a private copy of the
configuration so you can test upgrades with throwaway files.

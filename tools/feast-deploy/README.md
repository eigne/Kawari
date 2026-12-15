# Feast server operations

The Tokyo EC2 host checks `origin/master` at one-minute intervals. A new
revision builds on the host with Oodle enabled. A successful release replaces
the running version. If the candidate fails its startup checks, the updater
restores the previous release and its databases. A failed candidate stays
rejected until another commit is pushed or an administrator clears
`/opt/kawari/rejected-revision`.

The game-data bundle lives separately, under `/opt/kawari/bundle`. A commit
that advertises a different client build needs the matching bundle before the
host can deploy it. Player databases and server config are under
`/var/lib/kawari`. The build checkout is under `/var/lib/kawari-build`.

The host has no inbound Internet rules. Players use the host's Tailscale
address. AWS Systems Manager handles shell access independently of Tailscale.

## Operator commands

In a Systems Manager shell:

```bash
sudo systemctl status kawari
sudo journalctl -u kawari -n 100 --no-pager
sudo journalctl -u kawari -f
sudo systemctl restart kawari
sudo journalctl -u kawari-deploy -n 80 --no-pager
readlink -f /opt/kawari/current
curl -fsS http://127.0.0.1:21064/healthcheck
```

A restart or deployment disconnects anyone playing. Pause the deployment timer
with `sudo systemctl stop kawari-deploy.timer` before a match if pushes are
expected. Resume it with `sudo systemctl start kawari-deploy.timer`.

See [AWS Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html)
for interactive access and the AWS CLI plugin.

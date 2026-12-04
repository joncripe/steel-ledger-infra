# EC2 Mac dev instance

The `mac2.metal` dev instance ([modules/ec2-mac-dev/](../modules/ec2-mac-dev/), provisioned in [environments/dev-mac/](../environments/dev-mac/)) only opens port 22 in its security group. Port 5900 (VNC) is never exposed, so the desktop is reached by tunneling VNC through SSH.

The root is off in CI (`plan: false, apply: false` in [`.github/terraform-roots.json`](../.github/terraform-roots.json)) because a mac2.metal host has a 24-hour minimum bill. It's applied by hand when needed. See [ADR 0003](adr/0003-mac-access-ec2.md).

## One-time setup

Do this once per instance.

1. **Get the instance IP** (from `environments/dev-mac`):
   ```
   terraform output mac_dev_public_ip
   ```
2. **First SSH connection** (no tunnel yet):
   ```
   ssh -i <path-to-key>.pem ec2-user@<public_ip>
   ```
3. **Set the `ec2-user` password** (used for VNC login):
   ```
   sudo passwd ec2-user
   ```
4. **Enable Screen Sharing:**
   ```
   sudo launchctl enable system/com.apple.screensharing
   sudo launchctl load -w /System/Library/LaunchDaemons/com.apple.screensharing.plist
   sudo /System/Library/CoreServices/RemoteManagement/ARDAgent.app/Contents/Resources/kickstart -activate -configure -access -on -configure -allowAccessFor -allUsers -configure -restart -agent -privs -all
   ```
5. **Set a legacy VNC password.** macOS defaults to Apple-only auth, which most non-Apple VNC clients (for example TightVNC) can't use, so this step is required. The password must be **8 characters or fewer** (a VNC protocol limit):
   ```
   sudo /System/Library/CoreServices/RemoteManagement/ARDAgent.app/Contents/Resources/kickstart -configure -clientopts -setvnclegacy -vnclegacy yes -setvncpw -vncpw "yourpw"
   ```
6. **Restart the service to apply it:**
   ```
   sudo launchctl unload /System/Library/LaunchDaemons/com.apple.screensharing.plist
   sudo launchctl load -w /System/Library/LaunchDaemons/com.apple.screensharing.plist
   ```
7. **Reconnect with the tunnel** and connect a VNC client, as in [Connecting](#connecting-day-to-day) below. Use the legacy VNC password from step 5, not the `ec2-user` account password from step 3.

## Connecting (day to day)

1. **Get the instance IP** (from `environments/dev-mac`):
   ```
   terraform output mac_dev_public_ip
   ```
2. **Open the tunnel** (leave this terminal open):
   ```
   ssh -i <path-to-key>.pem -L 5900:localhost:5900 ec2-user@<public_ip>
   ```
3. **Connect a VNC client** to `localhost::5900` using the legacy VNC password. **TightVNC is recommended.** RealVNC Connect's bundled client has an unrelated inbound-config bug that blocks this connection.

**To disconnect:** close the VNC client, then `Ctrl-C` or exit the SSH session to close the tunnel.

## Notes

- **Billing** is per Dedicated Host with a 24-hour minimum, whether or not the instance is stopped in between.
- **`terraform apply` can hang during host allocation** because of a known Terraform AWS provider bug related to `InsufficientHostCapacity`. If host creation is still running after about 10 minutes, that's the likely cause, and it's not worth waiting out. Workaround: cancel the apply, then allocate the host with the AWS CLI instead of the provider:
  ```
  aws ec2 allocate-hosts --instance-type mac2.metal --availability-zone <az> --auto-placement on --quantity 1
  ```
  Once that succeeds, run `terraform import module.ec2_mac_dev.aws_ec2_host.mac_dev <host-id>` to bring the host under management, and re-run `apply`.

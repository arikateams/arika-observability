# Ansible: Arika host bootstrap and Nginx proxy

The playbook bootstraps Ubuntu 22.04/24.04 and configures the Nginx proxy.
The `host_bootstrap` role installs Node.js 22, PM2 with systemd startup, Docker
Engine, and the Docker Compose plugin, then creates the `arika` account with the
supplied SSH public key. It locks the root password and sets `PermitRootLogin
prohibit-password`, so root key login remains available and SSH password auth
for other accounts is unchanged.

The `arika` account is added to `sudo` and `docker` and receives passwordless
sudo for unattended automation. Docker group membership and passwordless sudo
both grant root-equivalent privileges.

The `nginx_proxy` role installs Nginx and configures:

- `arika.com.ng` and `www.arika.com.ng` to proxy to `127.0.0.1:3000`
- `api.arika.com.ng` to proxy to `127.0.0.1:3001`
- staging equivalents from `group_vars/staging.yml`

The hostnames are defaults and can be overridden in group variables. The role
configures the reverse proxy only; the frontend and backend must already be
running on the configured loopback ports. DNS must point the hostnames at the
target server. This HTTP configuration does not provision TLS certificates.
Build the frontend with `NEXT_PUBLIC_API_URL` set to the matching API hostname,
and set the backend `FRONTEND_URL` to the matching frontend origin for CORS.

## Prepare an inventory

From `arika-platform/ansible`, copy an example inventory, replace its
documentation-only IP address, and set `arika_deploy_ssh_public_key` to the
public key for the `arika` user:

```sh
cp inventories/staging/hosts.example.yml inventories/staging/hosts.yml
cp inventories/production/hosts.example.yml inventories/production/hosts.yml
```

The real inventory files are ignored by Git. Configure bootstrap SSH access
through your SSH agent or `--private-key`; do not put private keys in the
inventory or commit host credentials.

## Check and apply

Install Ansible on the control machine. Use the existing Ubuntu admin account
for the first run; the playbook creates `arika` and installs its public key.
Review the proposed changes before applying:

```sh
ansible staging -i inventories/staging/hosts.yml -m ping
ansible-playbook -i inventories/staging/hosts.yml site.yml --check --diff
ansible-playbook -i inventories/staging/hosts.yml site.yml
```

After the first run, update the inventory's `ansible_user` to `arika`, then
confirm key-based access before removing or restricting any other access.
After confirming the staging host, repeat with the production inventory. The
playbook validates Nginx and SSH configurations before reloading services. It
does not change firewall rules, deploy app releases, or configure TLS.

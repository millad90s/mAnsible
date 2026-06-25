# Ansible Infrastructure — Portfolio

[![Lint](https://github.com/millad90s/ansible/actions/workflows/lint.yml/badge.svg)](https://github.com/millad90s/ansible/actions/workflows/lint.yml)
[![Molecule](https://github.com/millad90s/ansible/actions/workflows/molecule.yml/badge.svg)](https://github.com/millad90s/ansible/actions/workflows/molecule.yml)
![Ansible](https://img.shields.io/badge/ansible-2.15%2B-blue)
![License](https://img.shields.io/badge/license-MIT-green)

A production-style Ansible repository that provisions and configures Linux
servers from bare cloud image to running services. Designed to be driven
standalone **or** consumed by Terraform as the configuration-management layer.

Every role is **idempotent**, **cross-platform** (Debian/Ubuntu + RHEL/Rocky),
linted, and (for the key roles) tested in CI with **Molecule**.

---

## What's inside

| Role            | Purpose                                                              |
|-----------------|---------------------------------------------------------------------|
| `common`        | Baseline: timezone, packages, admin users, SSH hardening, auto-updates |
| `firewall`      | Host firewall — UFW (Debian) / firewalld (RHEL)                     |
| `nginx`         | nginx with templated virtual hosts + `/healthz` endpoint            |
| `apache`        | Apache HTTP server with templated vhosts and modules               |
| `docker`        | Docker CE from the official repo + daemon tuning                   |
| `kubernetes`    | kubeadm/kubelet/kubectl + containerd, optional control-plane bootstrap |
| `node_exporter` | Prometheus node_exporter as a hardened systemd service            |

```
.
├── ansible.cfg              # sane defaults, SSH multiplexing, yaml output
├── requirements.yml         # Galaxy collections
├── Makefile                 # make deps / lint / test / site
├── inventories/
│   ├── production/          # hosts.yml + group_vars
│   └── staging/
├── playbooks/
│   ├── bootstrap.yml        # first-contact: ensure Python on minimal images
│   ├── site.yml             # master convergence playbook
│   ├── webserver.yml        # web tier only
│   └── kubernetes.yml       # stand up a kubeadm cluster
└── roles/                   # see table above
```

---

## Quick start

```bash
# 1. Install dependencies (collections + lint/test tooling)
make deps

# 2. Lint and syntax-check
make lint
make syntax

# 3. Edit an inventory and add your hosts + SSH key
$EDITOR inventories/production/hosts.yml
$EDITOR inventories/production/group_vars/all.yml   # set common_admin_users.ssh_key

# 4. Bootstrap a fresh box, then converge everything
ansible-playbook playbooks/bootstrap.yml -u root -k
ansible-playbook playbooks/site.yml

# Target a subset
ansible-playbook playbooks/site.yml --limit nginx_servers --tags nginx
```

Dry-run anything safely with check mode + diff:

```bash
ansible-playbook playbooks/site.yml --check --diff
```

---

## Using this repo from Terraform

This repo is built to be the **config layer** behind Terraform. Two common
patterns:

**1. Render the inventory from Terraform, then call Ansible** (`local-exec`):

```hcl
resource "local_file" "inventory" {
  filename = "${path.module}/ansible/inventories/production/hosts.yml"
  content  = templatefile("${path.module}/templates/hosts.yml.tftpl", {
    web_ips = aws_instance.web[*].public_ip
  })
}

resource "null_resource" "provision" {
  depends_on = [aws_instance.web]
  provisioner "local-exec" {
    command = <<-EOT
      ansible-playbook -i ${local_file.inventory.filename} \
        ansible/playbooks/site.yml
    EOT
  }
}
```

**2. Skip static inventory entirely** with a dynamic inventory plugin
(e.g. `amazon.aws.aws_ec2`) and just tag your instances — Ansible groups
hosts by tag and the same playbooks apply unchanged.

Because every role exposes its configuration through `defaults/main.yml`, you
can pass environment-specific values straight from Terraform via `group_vars`
or `--extra-vars`.

---

## Kubernetes cluster

`playbooks/kubernetes.yml` brings up a `kubeadm` cluster: it preps every node
(swap off, kernel modules, sysctl), installs containerd + the kube toolchain,
initializes the control plane, installs a CNI (Flannel by default), and prints
the worker join command.

```bash
ansible-playbook playbooks/kubernetes.yml
# For a single-node lab, set kubernetes_remove_control_plane_taint: true
```

---

## Testing

Roles are tested with [Molecule](https://ansible.readthedocs.io/projects/molecule/)
using Docker.

```bash
cd roles/nginx && molecule test     # full create → converge → idempotence → verify → destroy
```

### GitHub Actions pipelines

| Workflow         | Trigger                       | What it does                                              |
|------------------|-------------------------------|----------------------------------------------------------|
| `lint.yml`       | push / PR                     | yamllint, ansible-lint (production profile), syntax check |
| `molecule.yml`   | push / PR                     | Molecule matrix: `common` & `nginx` × Ubuntu/Debian/Rocky |
| `release.yml`    | tag `v*.*.*`                  | re-lints, then cuts a GitHub release with generated notes |
| `dependabot.yml` | weekly                        | bumps GitHub Actions and Python tooling                   |

Cut a release:

```bash
git tag v1.0.0 && git push origin v1.0.0
```

---

## Conventions

- **Idempotent** — re-running converges, never churns. Handlers for restarts/reloads.
- **Cross-platform** — `ansible_os_family` branching; no hard-coded distro paths.
- **Config via defaults** — every knob lives in `roles/<role>/defaults/main.yml`.
- **Secrets** — keep real keys/passwords out of git; use Ansible Vault
  (`ansible-vault`) or inject from Terraform/CI. `.gitignore` blocks the obvious ones.

## License

MIT — see [LICENSE](LICENSE).

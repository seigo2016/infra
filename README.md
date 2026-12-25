# Infra
seigo2016.workの次期インフラ構成を管理するリポジトリ

## リポジトリ構造
```
proxmox-terraform/
├── terraform/            # Terraform設定
│   ├── prod/             # 本番環境
│   ├── modules/          # 再利用可能なTerraformモジュール
│       ├── kubernetes/   # K8sクラスター設定
│       ├── proxmox/      # Proxmox設定
├── ansible/              # クラスター設定用Ansible
```

## セキュリティと環境変数の設定
以下の環境変数を設定
### Proxmox API設定

```bash
export TF_VAR_api_url="https://your-proxmox-server.example.com/api2/json/"
export TF_VAR_cf_client_id="your-cloudflare-client-id"
export TF_VAR_cf_client_secret="your-cloudflare-client-secret"
export TF_VAR_api_token_id="your-proxmox-api-token-id"
export TF_VAR_api_token_secret="your-proxmox-api-token-secret"
```

### ネットワーク設定

```bash
export TF_VAR_master_ip="192.168.1.100"
export TF_VAR_worker_ips='["192.168.1.101", "192.168.1.102", "192.168.1.103"]'
export TF_VAR_hermes_agent_ip="192.168.1.110"
export TF_VAR_network_prefix="24"
export TF_VAR_gateway="192.168.1.1"
```

### research-ops Control Plane

専用 VM `research-ops-cp` に API、engine、PostgreSQL 18 を置き、Cloudflare Tunnel と
Access で `research-ops.seigo2016.com` に公開する。Cloudflare 側は `terraform/cloudflare`、
VM は `terraform/prod/research-ops-cp.tf`、ホストは `ansible/setup-research-ops-cp.yml`。
バックアップは pgBackRest と週 1 回の `pg_dump` を R2 に送る。

```bash
export TF_VAR_research_ops_cp_ip="192.168.1.120"
export TF_VAR_cloudflare_api_token="..."   # terraform/cloudflare 用
export TF_VAR_cloudflare_account_id="..."
export TF_VAR_cloudflare_zone_id="..."
export TF_VAR_cloudflare_team_name="..."
```

手順は [`docs/standards/research-ops-cp-restore.md`](docs/standards/research-ops-cp-restore.md)。

### Hermes Agent プロビジョニング

`ansible/setup-hermes.yml` は NousResearch/hermes-agent を標準 VM に導入する。
共通 OS baseline (timezone / NTP / unattended-upgrades / 共通 apt パッケージ /
Python 3.11 アサート) は `ansible/base.yml` に切り出されており、本 playbook が
`import_playbook` で先に呼ぶ。
playbook は VM 上の `/etc/hermes-agent/.env` に upstream の `.env.example` をシード
（既存ファイルは上書きしない）するのみで、API キーの埋め込みは行わない。
デプロイ後に運用者が SSH で `.env` を編集するか、VM 内で `hermes setup` / `hermes config set`
を使って設定し、`sudo systemctl restart hermes-agent` する。

```bash
# 1. VM を作成（terraform apply 済み前提）
ansible-playbook -i ansible/inventory.yml ansible/setup-hermes.yml

# 2. API キーを投入して再起動
ssh -J ss debian@"$TF_VAR_hermes_agent_ip" \
  'sudo -u hermes editor /etc/hermes-agent/.env && sudo systemctl restart hermes-agent'
```

秘密管理は SOPS+age への移行が ToBe (`hermes-agent` repo の
`docs/standards/secrets-management.md` 参照)、現状は手動投入が暫定措置。

### 一時の network 測定用 VM

この VM と専用 Tunnel は通常は作成されない。作成時だけ次を export し、`terraform/prod`
と `terraform/cloudflare` の両方で apply する。`meas_allowed_ips` は sensitive で、作成時だけ
必須になる。値を tfvars や inventory に書かない。

```bash
export TF_VAR_meas_enabled=true
export TF_VAR_meas_vm_ip="<measurement-vm-ip>"
export TF_VAR_meas_allowed_ips='["<allowed-source-cidr>"]'
export TF_VAR_meas_origin_services='{"lab-a":"http://127.0.0.1:<port>", ...}'   # terraform/cloudflare
```

Cloudflare の sensitive output `meas_tunnel_token` を
`MEAS_CLOUDFLARED_TUNNEL_TOKEN` として環境に渡し、`MEAS_LAN_CIDR`（VM へ SSH を通す範囲）を
設定してから、`ansible-playbook -i ansible/inventory.meas.example.yml ansible/setup-meas.yml` を
実行する。inventory は値を環境変数からだけ読むので、コピーや編集は要らない。SSH の鍵は
`SSH_PRIVATE_KEY_PATH`（`MEAS_VM_SSH_KEY` で上書きできる）。測定用 HTTP origin は VM の loopback（127.0.0.1）
にだけ bind し、inbound は測定 LAN からの SSH だけを許可する。

終了時は `TF_VAR_meas_enabled=false` にして両方で apply すると、この一時の VM と
専用 edge resource を削除できる。

IP のみを login なしで通すため、Access policy は IP CIDR selector を含む `bypass` を使う。
Cloudflare provider v5.28.1 の [`cloudflare_zero_trust_access_policy` schema](https://registry.terraform.io/providers/cloudflare/cloudflare/5.28.1/docs/resources/zero_trust_access_policy) は `bypass` と `ip` selector を提供し、[Cloudflare Access policy documentation](https://developers.cloudflare.com/cloudflare-one/access-controls/policies/) は Bypass が一致する traffic の Access enforcement を無効化すると説明している。従って指定 CIDR だけが非対話で origin に届き、それ以外は Access の default deny のままになる。

### sensorpi の Raspberry Pi への SSH

センサー共有の実験（`seigo2016/sensorpi`）に使う自宅の Raspberry Pi 用に、専用の Tunnel を
`terraform/cloudflare/sensorpi.tf` で作る。経路は `ssh-sensorpi.seigo2016.com` → Pi の
`ssh://localhost:22` の 1 本だけで、Access は既存の account policy「Private」だけを通す
（service token は作らない。policy が reusable の allow でなければ plan で止まる）。
cloudflared も Access の token を確かめる（research-ops と同じ）。長く動かす機材なので、
meas と違って `terraform.tfvars` で有効にしてある。

```bash
cd terraform/cloudflare && terraform plan && terraform apply
(umask 077; rm -f ~/sensorpi-tunnel.token; terraform output -raw sensorpi_tunnel_token > ~/sensorpi-tunnel.token)
scp ~/sensorpi-tunnel.token <user>@sensorpi.local:tunnel.token && rm ~/sensorpi-tunnel.token
```

Pi 側は Ansible ではなく sensorpi のキットが入れる（家の中から
`ssh <user>@sensorpi.local 'cd sensorpi && TUNNEL_TOKEN_FILE=~/tunnel.token setup/bootstrap.sh; rm -f ~/tunnel.token'`。
sudo を付けない。手順は sensorpi の `kit/README.md` 4 章「家の外から入る」）。入れ方は
`ansible/roles/cloudflared` と同じ（Cloudflare の apt repository、root だけが読める
`/etc/cloudflared/tunnel-token.env`、`--no-autoupdate` の unit）。クライアントは
`cloudflared access ssh --hostname %h` を ProxyCommand に使う（sensorpi の `kit/mac/ssh_config.example`）。

実験が終わったら、Pi で `sudo systemctl disable --now cloudflared` を流してから
`sensorpi_enabled = false` にして apply すると、この Tunnel と DNS と Access application が消える。

### MCP サーバプロビジョニング

`ansible/setup-mcp-servers.yml` は Hermes VM 上に MCP server 群を `uv_python_service`
role でデプロイする。各 MCP server は localhost (`127.0.0.1`) bind の HTTP 常駐
サービスとして展開される。設計と運用標準は `hermes-agent` repo の
`docs/plans/google-integration.md` および `docs/standards/*.md` を参照。

```bash
# 1. base.yml + Hermes 本体が既に流れていること
ansible-playbook -i ansible/inventory.yml ansible/setup-hermes.yml

# 2. MCP server 群をデプロイ
ansible-playbook -i ansible/inventory.yml ansible/setup-mcp-servers.yml

# 3. /etc/<service>/.env に OAuth client credentials を投入 (現状は手動、ToBe は SOPS)
ssh -J ss debian@"$TF_VAR_hermes_agent_ip" \
  'sudo -u gwmcp editor /etc/google-workspace-mcp/.env'
ssh -J ss debian@"$TF_VAR_hermes_agent_ip" \
  'sudo systemctl restart google-workspace-mcp'

# 4. 初回 OAuth は SSH port forward + Hermes / workspace-cli から発火
ssh -L 8080:127.0.0.1:8080 -J ss debian@"$TF_VAR_hermes_agent_ip"
# ブラウザで Google 承認 (詳細は hermes-agent の docs/plans/google-integration.md)
```

新しい MCP server を追加する時は `ansible/setup-mcp-servers.yml` の
`mcp_servers` リストに 1 エントリ追加し、`hermes-agent` repo の
`docs/standards/port-allocation.md` から空き port を割当てる。

## Kubernetes クラスタ運用

クラスタの構成・運用手順・未対応作業は [`docs/`](docs/) に集約している。
README には複製せず、参照だけを残す。

| ファイル | 内容 |
|---|---|
| [`docs/README.md`](docs/README.md) | クラスタ全体の構成、よく使う確認コマンド |
| [`docs/known-issues.md`](docs/known-issues.md) | 未対応作業の一覧 |
| [`docs/standards/longhorn.md`](docs/standards/longhorn.md) | Longhorn の現構成と保守作業の手順 |
| [`docs/standards/vault.md`](docs/standards/vault.md) | Vault / ESO の unseal 手順 |
| [`docs/standards/k8s-cert-renewal.md`](docs/standards/k8s-cert-renewal.md) | kubeadm 証明書の期限切れとクラスタ全断からの復旧 |
| [`docs/standards/research-ops-cp-restore.md`](docs/standards/research-ops-cp-restore.md) | research-ops Control Plane の構築、バックアップ、復元 |

kubeadm のリーフ証明書は**有効期限1年**で、切れるとクラスタが全断する。
定期的に確認すること。

```bash
ssh k8s-master 'sudo kubeadm certs check-expiration'
```


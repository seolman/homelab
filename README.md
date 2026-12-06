# Homelab & AgentOps Monorepo (v4)

Proxmox VE(HA + AI 독립 노드), TrueNAS 10GbE 공유 스토리지, N100 PBS, 라즈베리파이·개조 구형 스마트폰(`Arcane`), UniFi 10GbE 네트워크, 그리고 OCI Ampere(`Dokploy`)를 단일 선언형 코드베이스와 AI 에이전트(**AgentOps**)로 운영하기 위한 모노레포입니다.

전체 아키텍처 배경, 메모리 예산, 네트워크 VLAN 및 향후 Kubernetes(`kubeadm` + `KubeVirt`) 전환 전략은 [`docs/architecture-v4.md`](./docs/architecture-v4.md)에서 확인할 수 있습니다.

---

## 아키텍처 요약

| 계층 / 노드 | 하드웨어 스펙 | 네트워크 | 핵심 역할 |
| :--- | :--- | :--- | :--- |
| **`pve-ai`** *(독립 PVE)* | i5-13600KF / 32→64GB / **AI PRO R9700 (32GB)** | 10GbE | 로컬 LLM 추론(`vm-ai-inference`) + 자율 운영 에이전트 & GitHub Runner(`vm-ai-agent`) |
| **`pve-main`** *(예정, 주력 HA)* | Ryzen AI 9 HX 370 / 24GB / 내장 배터리 UPS | 10GbE | 실시간 HA 코어 프로덕션 VM(`vm-infra-state`, `vm-core-prod`, `vm-haos`) 및 미디어 LXC |
| **`pve-test`** *(현재 주력 → 보조 HA)* | i7-9750H / 24GB / GTX 1660 Ti (6GB) / 배터리 | 1GbE | 초기 코어 호스트 → 추후 실시간 HA 페일오버 대기 + `Frigate`(NVENC) + 온디맨드 게임 서버 |
| **`truenas`** *(예정)* | SSD 2베이 미러 + HDD 2베이 미러 | 10GbE | `ssd-fast`(Proxmox HA 공유 디스크 RPO=0, AI 모델 캐시) + `hdd-tank`(미디어, Immich 원본) |
| **`n100-pbs`** | Intel N100 / 8GB / 1TB SATA SSD | 1G/2.5G | **Proxmox Backup Server**(중복제거 백업, Layer-0 복구 금고) + **Corosync QDevice** |
| **`rpi-*`** | Raspberry Pi 노드들 (PoE) | 1GbE | **Arcane** 메인 — 내부 DNS, 통합 관제(`VictoriaMetrics/Logs`), 가벼운 개인용 Docker 앱 |
| **`phone-*`** | 부트로더 언락 + `postmarketOS`/커스텀 커널 (충전 50% 고정) | Wi-Fi / USB | **Arcane** ARM64 엣지 워커 — Stateless 검색(`SearXNG`), 크롤러, 분산 헬스체크 프로브 |
| **`oci-ampere`** | OCI Ampere A1 (4 OCPU / 24GB RAM) | 공인 IP + VPN | **Dokploy** PaaS — 외부 공개 경량 웹서비스 전용 + 홈랩 외부 생존 감시(`Gatus`) |

---

## 디렉토리 구조

```text
homelab/
├── AGENTS.md                   # AI 에이전트 작업 헌법 (변경 규칙, 시크릿 격리, PR 절차)
├── docs/
│   └── architecture-v4.md      # 마스터 아키텍처 설계서
├── catalog/
│   └── topology.yaml           # 전체 노드, VLAN, IP, VMID, RAM 예산을 정의한 단일 매니페스트
├── bootstrap/                  # [Layer 0] 100% 로컬 시크릿(OpenBao) & State(Garage S3) 부트스트랩
├── tofu/                       # [Layer 1] OpenTofu 인프라 프로비저닝 (Proxmox VM/LXC, OCI)
│   ├── modules/                # proxmox-vm, proxmox-lxc 재사용 모듈
│   └── stacks/                 # core-ha, ai-node, cloud-oci
├── ansible/                    # [Layer 2] 호스트 커널(VFIO), QDevice, RPi, 스마트폰(50% 충전 제한) 설정
├── stacks/                     # [Layer 3] 플랫폼별 선언형 Docker Compose 정의
│   ├── core-vm/                # Caddy, Pocket ID, Vaultwarden, Immich, Paperless-ngx
│   ├── media-vision/           # Jellyfin + Arr 스택(LXC), Frigate NVR(LXC)
│   ├── ai-node/                # vLLM/LiteLLM 추론 스택 & 에이전트/Runner 스택
│   ├── arcane-rpi/             # DNS, VictoriaMetrics/Logs, 개인용 경량 컨테이너
│   ├── arcane-phones/          # 구형 스마트폰용 Stateless 엣지 워커 스택
│   └── dokploy-oci/            # OCI 외부 감시 및 퍼블릭 웹 배포 가이드
└── agent-ops/                  # [Layer 4] Read-Only MCP 설정, 시크릿 생성 래퍼, 조건부 자가 치유 정책
```

---

## 단계별 부트스트랩 순서

1. **Phase 1 (현재 보유 장비 착수)**
   - `n100-pbs`에 Proxmox Backup Server 설치
   - `bootstrap/infra-state/` 가이드에 따라 `pve-test`에 `vm-infra-state`(`OpenBao` + `Garage` S3) 기동
   - `pve-ai` VFIO 패스스루 적용(`ansible/playbooks/pve-ai-vfio.yaml`) 후 추론/에이전트 VM 및 GitHub Self-Hosted Runner 가동
   - `rpi-*` 및 `phone-*` 노드에 Arcane 워커 세팅(`ansible/playbooks/rpi-arcane.yaml`, `phone-edge-worker.yaml`)
   - `oci-ampere` 프로비저닝(`tofu/stacks/cloud-oci`) 및 Tailscale 관리망 연결
2. **Phase 2 (UniFi 10G + TrueNAS 도입)**
   - VLAN 10~50 구성 및 TrueNAS 10G NFS/iSCSI 마운트 후 Proxmox `Move Storage`로 무중단 디스크 이동
3. **Phase 3 (`pve-main` 은퇴 합류)**
   - `pve-main` + `pve-test` + `n100-pbs(QDevice)` HA 클러스터 결합 및 코어 HA VM 라이브 마이그레이션
4. **Phase 4 (선택적 미래 전환)**
   - 보조 노드 `pve-test`를 활용한 `kubeadm` + `KubeVirt` + `democratic-csi` 파일럿 검증

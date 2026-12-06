# 차세대 하이브리드 홈랩 & AgentOps 마스터 아키텍처 설계서 (v4)

본 설계서는 인터뷰를 통해 확정한 요구사항을 바탕으로 기존 [`seolman/homelab`](file:///home/antigravity/seolman/homelab) 구조를 완전히 백지화하고, **보유/도입 예정 하드웨어의 물리적 특성 극대화**, **100% 로컬 주권형 State·시크릿 관리**, **AI 에이전트 친화적 선언형 운영(AgentOps)**, 그리고 **향후 Kubernetes(`kubeadm` + `KubeVirt`) 전환 유연성**까지 모두 충족하도록 처음부터 새로 설계한 청사진입니다.

---

## 1. 핵심 아키텍처 설계 원칙

1. **장애 도메인(Blast Radius) 완벽 격리**
   - **`pve-ai` (독립 노드)**: 추론 서버와 자율 에이전트 서버만 전담. GPU 드라이버/커널 실험이나 고부하 작업으로 재부팅해도 홈랩 코어 서비스에 영향 제로.
   - **`pve-main` ↔ `pve-test` (실시간 HA 페일오버 쌍)**: 프로덕션 VM은 TrueNAS 10G SSD 공유 스토리지 위에서 데이터 유실 없는(`RPO=0`) 실시간 페일오버 구성(2노드 쿼럼은 `N100`의 `QDevice`로 해결). 은퇴 노트북의 **내장 배터리가 자연 UPS 역할**을 수행하여 순간 정전에도 호스트 보호.
   - **라즈베리파이 + 개조 구형 스마트폰 (`Arcane` ARM64 클러스터)**: 내부용 경량 컨테이너 및 상태 없는(Stateless) 엣지 워커 전담.
   - **`OCI Ampere` (`Dokploy` 퍼블릭 PaaS)**: 외부 불특정 다수에게 공개할 가벼운 웹서비스 전용. 집 인터넷/전원 장애와 완전히 분리되며 홈랩과는 관리망(VPN)으로만 연결.
2. **가상화 실행 단위의 명확한 기준**
   - **Proxmox VM**: 실시간 HA가 필요한 프로덕션 서비스, 전용 커널/OS(`Home Assistant OS`), PCIe GPU 패스스루(`R9700`), 고부하 격리 워크로드(게임 서버).
   - **Proxmox LXC**: HA가 불필요한 서비스(미디어 트랜스코딩, CCTV 비전 분석, 개발 샌드박스 등). `pve-main`과 `pve-test`의 **24GB 메모리 한계**를 극복하고 iGPU/dGPU 디바이스 마운트를 가볍게 처리.
   - **Docker Compose (`Arcane` / `Dokploy`)**: 내부용 경량 앱은 라즈베리파이·스마트폰(`Arcane`)에, 외부 공개 경량 웹앱은 `OCI`(`Dokploy`)에 일관되게 배포.
3. **100% 로컬 호스팅 시크릿 & IaC State**
   - 외부 클라우드 오브젝트 스토리지 의존 없이 TrueNAS 10G SSD 풀과 N100 PBS를 결합해 자체 시크릿 서버(`OpenBao`)와 S3 호환 State 저장소(`Garage`)를 로컬에 구축.
4. **AI 에이전트 네이티브 운영 (Declarative GitOps + Read-Only MCP + 조건부 Self-Healing)**
   - 단일 GitHub 모노레포를 진실 공급원(SSoT)으로 삼아 에이전트가 전체 인프라 맥락을 완벽히 이해하고, 실시간 조회는 **Read-Only MCP**, 단순 장애 복구는 **사전 승인된 플레이북**, 설정/구조 변경은 **Git PR + 로컬 Self-Hosted Runner 자동 검증**으로 안전하게 통제.

---

## 2. 전체 인프라 토폴로지

```mermaid
flowchart TB
    Internet["외부 인터넷 사용자 / 지인"]

    subgraph Cloud["OCI (춘천/서울) - 퍼블릭 웹 전용"]
        OCI["OCI Ampere (4 OCPU / 24GB RAM) - Dokploy PaaS"]
    end

    subgraph Network["UniFi 네트워크 코어 (예정)"]
        UCG["UniFi Cloud Gateway Fiber (5Gbps IPS/IDS, 공인 IP 직수용)"]
        USW["UniFi USW-Pro-XG-8-PoE (10GbE 백본 + PoE++)"]
    end

    subgraph Compute10G["10GbE 고성능 컴퓨트 & 스토리지 계층"]
        TrueNAS["TrueNAS (10GbE) - SSD 2베이(공유 VM/State) + HDD 2베이(미디어/원본)"]
        PVEMain["pve-main (예정: HX AI 370 / 24GB / 10GbE / 배터리 UPS) - 주력 코어 노드"]
        PVEAI["pve-ai (독립: i5-13600KF / 64GB / AI PRO R9700 32GB / 10GbE) - 추론 & 에이전트"]
    end

    subgraph Edge1G["1G/2.5G 보조·백업 및 ARM64 엣지 계층"]
        PVETest["pve-test (현재 주력 -> 향후 HA 대기 & 테스트: i7-9750H / 24GB / 1660 Ti / 1GbE)"]
        N100["N100 (8GB / 1TB SATA SSD) - PBS 백업 서버 & QDevice 쿼럼 투표"]
        RPi["라즈베리파이 노드들 (PoE) - Arcane 메인 & 내부 경량 Docker"]
        Phones["구형 스마트폰들 (postmarketOS / 도커 커널) - Arcane 엣지 워커"]
    end

    Internet -->|"HTTPS (외부 경량 웹)"| OCI
    Internet -->|"광대역/저지연 직접 수용 (미디어, 게임 서버, Immich)"| UCG
    OCI <-->|"Tailscale / WireGuard (관리 및 배포 채널만 연결)"| UCG

    UCG ===|"10GbE SFP+ / RJ45"| USW
    USW ===|"10GbE"| TrueNAS
    USW ===|"10GbE"| PVEMain
    USW ===|"10GbE"| PVEAI

    USW -->|"1GbE"| PVETest
    USW -->|"1G/2.5G"| N100
    USW -->|"1GbE + PoE"| RPi
    USW -.->|"Wi-Fi / USB 랜"| Phones

    PVEMain <-->|"실시간 HA 페일오버 (TrueNAS SSD 공유 디스크)"| PVETest
    N100 -.->|"Corosync QDevice 투표 & 일일 증분 백업"| PVEMain
    N100 -.->|"Corosync QDevice 투표 & 일일 증분 백업"| PVETest
    N100 -.->|"VM 백업"| PVEAI
```

---

## 3. 노드별 하드웨어 맞춤 워크로드 배치

### 3.1 `pve-ai` — 순수 로컬 AI 추론 & 자율 에이전트 전용 (독립 Proxmox 노드)
* **하드웨어**: Intel i5-13600KF + 32GB(→64GB 확장) RAM + **AMD Radeon AI PRO R9700 (32GB VRAM)** + 10GbE
* **운영 방식**: 클러스터에 묶지 않는 **Standalone PVE 노드**로 격리하여 홈랩 코어와의 상호 간섭을 원천 차단합니다.

> [!IMPORTANT]
> `i5-13600KF`는 내장 그래픽(iGPU)이 없는 모델입니다. Proxmox 호스트에서 유일한 GPU인 `R9700`을 추론 VM에 깔끔하게 VFIO 패스스루하려면 호스트 커널 파라미터에 `iommu=pt video=efifb:off` 및 `amdgpu` 블랙리스트를 적용하고, 호스트는 SSH/Web UI 헤드리스로만 관리해야 재부팅 없는 안정적인 패스스루가 가능합니다.

| 구분 | 이름 | 사양 배분 (64GB 기준) | 배포 서비스 및 역할 |
| :--- | :--- | :--- | :--- |
| **VM 1** | `vm-ai-inference` | 10 vCPU / 24GB RAM + **R9700 32GB 패스스루** | • **LLM 추론 엔진**: `vLLM` / `llama.cpp` (ROCm/Vulkan 기반 32B~70B 양자화 코딩·추론 모델 상주)<br>• **통합 라우터**: `LiteLLM` (내부 모든 서비스와 에이전트에 단일 OpenAI 호환 API 제공)<br>• **멀티모달/보조 모델**: `Infinity`(RAG 임베딩·리랭커), `Faster-Whisper` + `Kokoro/Piper`(스마트홈 로컬 음성 비서 STT/TTS), 필요시 `ComfyUI` |
| **VM 2** | `vm-ai-agent` | 8 vCPU / 32GB RAM (CPU/메모리 전용) | • **자율 홈랩 운영 에이전트**: 알람 웹훅 수신기, 조건부 자가 치유(Self-Healing) 실행기, 코딩/PR 생성 에이전트<br>• **MCP 게이트웨이**: Proxmox, TrueNAS, UniFi, Arcane, Dokploy, 로그/메트릭용 Read-Only MCP 서버 호스팅<br>• **GitOps 실행기**: `seolman/homelab` 리포 전용 **GitHub Actions Self-Hosted Runner** 및 샌드박스 컨테이너<br>• **지식 베이스**: 홈랩 문서/히스토리 인덱싱용 경량 벡터 DB (`Qdrant`) |

*(추론 VM과 에이전트 VM을 분리해 두면 에이전트 컨테이너나 러너를 수시로 재시작·재배포해도 32GB VRAM에 적재된 대형 LLM 가중치가 내려가지 않습니다.)*

---

### 3.2 `pve-main` (예정) ↔ `pve-test` (현재 주력 → 향후 보조) — 코어 프로덕션 HA 및 미디어/게임 계층
* **`pve-main` (향후 은퇴 합류)**: AMD Ryzen AI 9 HX 370 (12C/24T, Radeon 890M, 50 TOPS NPU) + 24GB RAM + 10GbE + 내장 배터리
* **`pve-test` (현재 가동 중)**: Intel i7-9750H (6C/12T) + 24GB RAM + GTX 1660 Ti Mobile (6GB, Turing NVENC) + 1GbE + 내장 배터리
* **메모리 예산 전략 (24GB 한계 대응)**: 두 노트북 모두 물리 RAM이 **24GB**이므로, 상시 가동 코어 HA VM들의 합계 메모리를 **14~15GB 이내**로 설계하여 평상시 쾌적함을 유지하고 비상 페일오버 시에도 `pve-test`가 무리 없이 전부 수용할 수 있게 맞춥니다.

| 실행 단위 | 이름 | 위치 (`pve-main` 합류 후 기준) | HA 여부 | 할당 RAM | 배포 워크로드 및 선정 이유 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **VM (HA)** | `vm-infra-state` | `pve-main` (1순위) → `pve-test` (2순위) | **실시간 HA** | 1.5 GB | • **100% 로컬 시크릿 & State 코어**: `OpenBao`(시크릿 서버) + `Garage`(S3 호환 OpenTofu State 저장소). 초경량 Alpine VM으로 분리해 가장 먼저 부팅되고 가장 빠르게 백업/복원되도록 격리 |
| **VM (HA)** | `vm-core-prod` | `pve-main` (1순위) → `pve-test` (2순위) | **실시간 HA** | 10 GB | • **인그레스 & 인증**: `Caddy`(또는 `Traefik`) 리버스 프록시, `Pocket ID` / `Authelia` (통합 SSO)<br>• **개인 클라우드 프로덕션**: `Vaultwarden`, `Immich`(앱+DB+Redis, 원본 사진 폴더만 TrueNAS 10G NFS 마운트), `Paperless-ngx`(문서 관리) |
| **VM (HA)** | `vm-haos` | `pve-main` (1순위) → `pve-test` (2순위) | **실시간 HA** | 3 GB | • **스마트홈 코어**: `Home Assistant OS` 전용 VM (네트워크 기반 SLZB-06 등 PoE Zigbee/Thread 코디네이터를 쓰면 물리 USB 동글에 묶이지 않아 노트북 간 즉시 무중단 페일오버 가능!) |
| **LXC** | `lxc-media` | `pve-main` (합류 전엔 `pve-test`) | 비HA | 3 GB | • **미디어 & 자동화**: `Jellyfin`, `Sonarr`, `Radarr`, `Prowlarr`, `Bazarr`, `qBittorrent`<br>• LXC로 구성해 RAM 오버헤드를 줄이고 호스트 iGPU(`Radeon 890M`) 또는 `1660 Ti NVENC`를 마운트해 4K 하드웨어 트랜스코딩 처리, TrueNAS HDD 풀 마운트 |
| **LXC** | `lxc-vision` | `pve-test` (또는 `pve-main`) | 비HA | 2 GB | • **CCTV 비전 분석**: `Frigate` NVR + `go2rtc`. `pve-test`의 `GTX 1660 Ti`(TensorRT/NVDEC)를 전담 활용하면 `pve-main`의 CPU/RAM 부하를 완벽히 덜어줄 수 있음 |
| **VM (온디맨드)** | `vm-gameserver` | `pve-test` (`pve-main` 합류 후) | 비HA (자동 양보) | 8~14 GB (유동) | • **게임 서버**: `Pelican` / `Pterodactyl Wings` 기반 Minecraft, Palworld 등 운영<br>• 평상시 유휴 메모리가 넉넉한 `pve-test`에서 구동하되, `pve-main` 장애로 HA VM들이 넘어올 때만 Pre-hook 스크립트로 게임 서버를 일시 정지해 메모리를 양보하도록 구성 |
| **LXC (임시)** | `lxc-sandbox-*` | `pve-test` | 비HA | 1~4 GB | • AI 에이전트 테스트용 임시 컨테이너 및 향후 `kubeadm` 실험 환경 |

---

### 3.3 `TrueNAS` — 10GbE 공유 스토리지 및 대용량 데이터 허브
* **구성**: 10GbE NIC + **최소 SSD 2베이(ZFS Mirror) + HDD 2베이(ZFS Mirror)**
* **풀(Pool) 및 데이터셋 역할 분리**:
  1. **`ssd-fast` 풀 (SSD 2베이 미러 — 고IOPS 공유 계층)**
     * `pve-ha-vm` (NFSv4.2 `nconnect=4` 또는 iSCSI): `vm-infra-state`, `vm-core-prod`, `vm-haos` 등 HA VM들의 가상 디스크 저장. **노트북 내장 소비자용 SSD의 쓰기 수명 소모를 방지**하고 실시간(`RPO=0`) 라이브 마이그레이션을 제공하며, 향후 쿠버네티스 전환 시 `democratic-csi`로 즉시 연동됩니다.
     * `ai-models` (10G NFS): `pve-ai`가 마운트하는 대형 LLM 모델 가중치(`GGUF`, `safetensors`) 공용 창고 (10G 대역폭으로 초당 1GB 이상 빠른 모델 로딩 가능).
     * `app-cache` (10G NFS): Immich 썸네일/인코딩 캐시, Frigate 최근 이벤트 클립.
  2. **`hdd-tank` 풀 (대용량 NAS HDD 2베이 미러 — 벌크 계층)**
     * `media` (NFS/SMB): Jellyfin 및 Arr 스택용 단일 데이터셋 구조(하드링크/즉시 이동 지원).
     * `photos-library` (NFS): Immich 원본 사진·동영상 영구 보관소.
     * `archives`: ISO 이미지, 게임 서버 월드 영구 백업본, 콜드 아카이브.

---

### 3.4 `N100` (8GB RAM + 1TB SATA SSD) — 독립 백업 금고(PBS) 및 쿼럼 심판
TrueNAS가 모든 공유 VM 디스크를 품는 구조이므로, **TrueNAS와 물리적으로 완전히 분리된 `N100`**이 홈랩 전체의 생명줄(재해 복구) 역할을 맡습니다.
* **Proxmox Backup Server (PBS) 베어메탈 설치**:
  * `pve-main`, `pve-test`, `pve-ai`의 모든 VM 및 LXC를 일 단위로 **블록 중복 제거(Deduplication) + Zstd 압축 증분 백업** (실제 수 TB 분량의 VM도 1TB SSD 안에 수십 일 치 스냅샷 보관 가능).
  * 비상시 TrueNAS가 디스크 교체나 점검으로 완전히 내려가더라도, `N100 PBS`에서 `pve-test` 로컬 디스크로 핵심 VM을 즉시 복원해 서비스 재개 가능.
* **Corosync `QDevice` 데몬 (`corosync-qnetd`)**:
  * PBS 호스트 위에 수 MB 수준의 공식 `corosync-qnetd` 패키지만 함께 띄워 `pve-main` + `pve-test` 2노드 클러스터에 **3번째 쿼럼 투표권** 제공.
* **레이어 0 부트스트랩 백업 보관**:
  * TrueNAS 설정 DB(`truenas-config`)와 `vm-infra-state`(로컬 시크릿·OpenTofu State)의 암호화 덤프를 별도 로컬 파티션에도 일일 보관해 순환 의존성 없는 복구 보장.

---

### 3.5 `라즈베리파이 노드들` (`Arcane` 메인) — 초저전력 네트워크 생존 계층 & 개인용 경량 Docker
Proxmox나 TrueNAS를 통째로 재부팅해도 **집안 인터넷(DNS)과 관제 눈(모니터링)은 절대 죽지 않도록** PoE 전원 기반 라즈베리파이에 배치합니다.
* **코어 네트워크 & 관제 컨테이너 (`Arcane` 관리)**:
  * **내부 DNS & 광고 차단**: `Technitium DNS` 또는 `AdGuard Home` (2대 이상일 경우 Primary/Secondary 이중화, `*.homelab` 내부 도메인 라우팅).
  * **통합 관제 수집기**: `VictoriaMetrics`(초경량 메트릭) + `VictoriaLogs`(초경량 통합 로그 — Loki 대비 RAM 1/5 수준) + `Alertmanager` + `Grafana` (모니터링 서버가 Proxmox 바깥에 있어야 Proxmox/TrueNAS 장애 시에도 `pve-ai` 에이전트와 휴대폰으로 정확히 알람 전송 가능).
  * **알림 & 전원 감시**: `ntfy`(자체 푸시 알림 서버), 노트북 배터리 잔량 웹훅 감시 데몬.
* **내부용 가벼운 개인용 Docker 앱 (`Arcane` 관리)**:
  * `Homepage` 또는 `Glance`(홈랩 대시보드), `Miniflux`/`FreshRSS`, `Karakeep`/`Linkwarden`(북마크), `Stirling-PDF`, `IT-Tools`, `PairDrop` 등.

---

### 3.6 `구형 스마트폰 노드들` (`postmarketOS` / 커스텀 커널) — ARM64 `Arcane` 엣지 워커
* **리눅스/도커 노드 개조 표준**:
  1. 스냅드래곤 계열 메인라인 지원 기기는 **`postmarketOS` (Alpine 기반)** 설치를 최우선으로 하여 안드로이드 프레임워크 오버헤드를 완전히 제거하고 네이티브 `dockerd` + `Arcane Agent` 구동.
  2. 메인라인 미지원 기기는 부트로더 언락 후 `cgroups v2`, `namespaces`, `overlayfs` 플래그가 활성화된 커스텀 커널 빌드 + `zram` 활성화.

> [!CAUTION]
> 스마트폰을 상시 전원에 연결해 서버로 돌릴 때 가장 큰 위험은 **리튬 폴리머 배터리 스웰링(배부름/화재)**입니다. 반드시 커널 배터리 컨트롤러(`/sys/class/power_supply/battery/charge_control_end_threshold` 또는 루팅 모듈 `ACC`)로 **최대 충전량을 `50%`로 하드락** 걸거나, 스마트 플러그와 연동해 `40% ~ 55%` 구간에서만 충·방전되도록 설정해야 합니다.

* **어울리는 워크로드 (Wi-Fi 지터 및 쓰로틀링에 강건한 Stateless 작업 위주)**:
  * **AI 에이전트용 웹 수집/검색 워커**: `SearXNG`(프라이빗 메타 검색 엔진 — AI 에이전트의 웹 검색 도구로 연동), 경량 웹 페이지 파서/크롤러 컨테이너.
  * **분산 헬스체크 프로브**: 외부/내부 망 품질 측정 및 `Gatus`/`Uptime Kuma` 프로브.
  * **경량 봇 & 비상 통신 게이트웨이**: Discord/Telegram 챗봇 브릿지, 남는 알뜰폰 데이터/SMS 유심 장착 시 인터넷 단절 상황에서 `ModemManager`로 비상 SMS 알람을 쏘는 Out-of-Band 게이트웨이.

---

### 3.7 `OCI Ampere` (4 OCPU / 24GB RAM) — 퍼블릭 웹 전용 PaaS (`Dokploy`)
* **배포 워크로드**: 외부 공개용 개인 웹서비스, 사이드 프로젝트 백엔드/프론트엔드, 기술 블로그, 외부 웹훅 수신 API 등을 `Dokploy`로 깔끔하게 격리 운영.
* **보조 역할 (외부 감시자)**: 홈랩 외부에서 집 `UniFi Fiber` 공인 IP 및 공개 서비스의 생존 여부를 감시하는 경량 `Gatus` 인스턴스를 하나 띄워, 집 전체 정전이나 ISP 장애 시에도 즉시 알림을 받을 수 있게 구성.
* **보안 원칙**: `Dokploy` 관리자 대시보드 포트(`3000`)와 SSH는 공인 인터넷에 닫아두고, 오직 **Tailscale/WireGuard 관리망**을 통해서만 본인 및 `pve-ai`의 GitOps 러너가 접근하도록 잠금.

---

## 4. 네트워크 및 VLAN 보안 설계 (UniFi 10G 스택)

### 4.1 물리 포트 매핑 가이드 (`UCG-Fiber` + `USW-Pro-XG-8-PoE`)
* **10GbE 연결 대상**: `TrueNAS` (10G), `pve-ai` (10G), 향후 `pve-main` (USB4/썬더볼트 10GbE 어댑터), `UCG-Fiber ↔ USW-Pro-XG-8-PoE` 업링크 (10G SFP+ DAC 케이블 권장 — RJ45 PoE 포트 절약).
* **PoE / 1G~2.5G 연결 대상**: 라즈베리파이 노드들(PoE HAT 활용 시 어댑터 선 정리 극대화), UniFi Wi-Fi AP(구형 스마트폰 워커 및 모바일 기기용), `N100 (PBS)`, `pve-test`, 네트워크형 Zigbee 코디네이터.

### 4.2 VLAN 세그먼테이션 및 트래픽 흐름
1. **`VLAN 10 (Mgmt)`**: Proxmox 호스트 관리 인터페이스, TrueNAS Web UI, N100 PBS, UniFi 장비, 라즈베리파이 DNS/모니터링.
2. **`VLAN 20 (10G Storage 전용 서브넷)`**: `pve-main`, `pve-ai`, `pve-test`, `TrueNAS`의 스토리지 인터페이스를 같은 L2 브릿지 대역으로 묶어 **방화벽 라우팅(L3)을 거치지 않고 스위치 칩 레벨에서 10Gbps 풀속도로 NFS/iSCSI 통신** 수행.
3. **`VLAN 30 (Internal Apps & AI)`**: 내부 프로덕션 앱, `pve-ai` 추론/에이전트 VM, 라즈베리파이 Arcane 앱.
4. **`VLAN 40 (Public DMZ)`**: UniFi 공인 IP 포트포워딩을 직접 수용하는 리버스 프록시(`80/443`), 미디어 스트리밍, `vm-gameserver`(게임 서버 TCP/UDP 포트). **UCG-Fiber의 하드웨어 IPS/IDS를 활성화**하고, DMZ에서 내부 `VLAN 10/20/30`으로 향하는 연결을 전면 차단해 게임 서버 취약점이 뚫려도 홈랩 내부망은 안전하게 방어.
5. **`VLAN 50 (IoT & Edge Phones)`**: 스마트홈 기기, CCTV 카메라, Wi-Fi 구형 스마트폰 워커 (필요한 Arcane/모니터링 포트만 제한적 허용).

---

## 5. AI 에이전트가 관리하기 쉬운 아키텍처 (AgentOps 설계)

이질적인 기술 스택(Proxmox + TrueNAS + Arcane + Dokploy + UniFi)을 AI 에이전트가 실수 없이 관리하게 만드는 핵심은 **① 기계 가독형 모노레포 구조**, **② 평문 시크릿 제로 노출**, **③ 조회(MCP)와 변경(Git PR)의 엄격한 분리**입니다.

### 5.1 AI 에이전트 친화적 모노레포 디렉토리 구조 (`seolman/homelab` 개편안)

```text
homelab/
├── AGENTS.md                   # AI 에이전트 전용 헌법 (아키텍처 규칙, 금지 명령, PR 절차 명시)
├── catalog/
│   └── topology.yaml           # 전체 노드 IP, VLAN, 역할, 할당 RAM, 서비스 포트를 정의한 단일 매니페스트
├── bootstrap/                  # [Layer 0] 초기 1회 수동/반자동 부트스트랩 (vm-infra-state 복원/초기화)
├── tofu/                       # [Layer 1] OpenTofu 인프라 프로비저닝 (로컬 Garage S3 State 연동)
│   ├── modules/                # proxmox-vm, proxmox-lxc, dns-record 등 표준 모듈
│   └── stacks/
│       ├── core-ha/            # pve-main, pve-test HA VM 및 LXC 정의
│       ├── ai-node/            # pve-ai 추론/에이전트 VM 정의
│       └── cloud-oci/          # OCI Ampere 인스턴스 및 보안 리스트 정의
├── ansible/                    # [Layer 2] 호스트/OS 구성 관리
│   ├── inventories/            # catalog/topology.yaml 기반 인벤토리
│   └── playbooks/              # pve-host, truenas-mounts, rpi-docker, phone-postmarketos, vm-apps
├── stacks/                     # [Layer 3] 컨테이너 선언형 Compose 모음
│   ├── arcane-rpi/             # 라즈베리파이용 Docker Compose 스택 (Arcane Git Sync)
│   ├── arcane-phones/          # 구형 스마트폰 워커용 Stateless Compose 스택
│   ├── core-vm/                # vm-core-prod 및 lxc-media/vision 내부 Compose 스택
│   └── dokploy-oci/            # OCI Dokploy 배포용 퍼블릭 서비스 매니페스트
└── agent-ops/                  # [Layer 4] pve-ai 운영 에이전트 설정
    ├── mcp-config.json         # Read-Only MCP 서버 연결 설정
    └── self-healing/           # 사전 승인된 안전 조치 스크립트 (컨테이너 재시작, 캐시 정리 등)
```

> [!TIP]
> `catalog/topology.yaml` 파일 하나에 모든 노드 스펙·고정 IP·포트 번호·스토리지 마운트 경로를 정형화해 두면, AI 에이전트가 수십 개의 파일을 뒤지지 않고도 단 한 번의 파일 읽기로 포트 충돌이나 메모리 초과 없이 정확한 설정 코드를 생성할 수 있습니다.

### 5.2 조건부 자가 치유(Self-Healing) 및 GitOps 배포 흐름

```mermaid
sequenceDiagram
    participant Mon as "VictoriaMetrics / Logs (RPi)"
    participant Agent as "Ops AI Agent (pve-ai)"
    participant MCP as "Read-Only MCPs (PVE/TrueNAS/Arcane/UniFi)"
    participant Heal as "허용된 Self-Healing 러너"
    participant GH as "GitHub PR & Self-Hosted Runner"
    participant User as "관리자 (모바일/웹)"

    Mon->>Agent: 이상 징후 / 장애 알람 웹훅 발생
    Agent->>MCP: 실시간 로그·메트릭·컨테이너/VM 상태 조회 (Read-Only)
    MCP-->>Agent: 상태 데이터 반환 (원인 특정)

    alt 사전 허용된 일시적 장애 (응답 없는 컨테이너, 임시 디스크 캐시 포화 등)
        Agent->>Heal: 화이트리스트 플레이북 실행 (예: 컨테이너 1회 재시작)
        Heal-->>Agent: 복구 및 헬스체크 통과 확인
        Agent->>User: 메신저/ntfy로 원인 및 자동 복구 완료 요약 보고
    else 설정 오류·자원 부족·인프라 변경 필요
        Agent->>GH: 수정 코드 작성 및 새 브랜치/PR 생성 (평문 시크릿 없이 참조 키만 사용)
        GH->>GH: pve-ai Self-Hosted Runner가 자동으로 tofu plan / ansible --check / compose 검증
        Agent->>User: 진단 리포트 + 검증 완료된 PR 링크 전송
        User->>GH: 모바일/웹에서 PR 리뷰 후 Merge 승인
        GH->>GH: Self-Hosted Runner가 로컬 OpenBao 시크릿 주입 후 프로덕션 자동 반영
    end
```

### 5.3 100% 로컬 시크릿(`OpenBao`) & State(`Garage`)와 에이전트 보안 격리
1. **에이전트의 평문 시크릿 차단**:
   * Git 내의 모든 코드(`tofu/`, `ansible/`, `stacks/`)에는 실제 비밀번호가 절대 들어가지 않고 `${VAULT_SECRET_REF}` 또는 `openbao` 경로 이름만 기록됩니다.
   * 에이전트가 신규 서비스를 추가할 때는 전용 CLI 래퍼(`homelab-secret ensure <경로>`)만 호출할 수 있습니다. 이 래퍼는 로컬 `OpenBao` 내부에서 32자리 난수 비밀번호를 즉시 생성·저장하고 에이전트에게는 `"생성 완료(키 경로만 반환)"`만 응답하므로 **LLM 컨텍스트에 실제 비밀번호가 단 한 글자도 노출되지 않습니다.**
2. **초기 부팅 순환 의존성(Chicken-and-Egg) 해결**:
   * `OpenBao`와 `Garage`(OpenTofu S3 State)를 담은 초경량 `vm-infra-state` VM은 부팅 순서 1번(`Start Order = 1`)으로 지정됩니다.
   * 만일 TrueNAS와 호스트가 모두 초기화된 최악의 재해 상황에서도 `N100 PBS`에 백업된 `vm-infra-state` 스냅샷 하나만 먼저 복원(약 1분 소요)하면 전체 시크릿 서버와 OpenTofu State가 즉시 살아나 나머지 전체 홈랩을 코드로 재구축할 수 있습니다.

---

## 6. 단계별 구축 순서 및 향후 Kubernetes 전환 로드맵

현재 보유 장비와 구매/은퇴 예정 장비의 시차를 고려하여, **중간에 구조를 갈아엎지 않고 자연스럽게 확장되는 4단계 구축 순서**입니다.

| 단계 | 시점 / 준비 장비 | 핵심 실행 내용 |
| :--- | :--- | :--- |
| **Phase 1**<br>*(즉시 착수)* | 현재 보유 장비<br>(`pve-test`, `pve-ai`, `N100`, `RPi`, `구형폰`, `OCI`) | 1. `N100`에 **PBS** 설치<br>2. `pve-test` 로컬 디스크에 임시로 `vm-infra-state`(`OpenBao`+`Garage`), `vm-core-prod`, `vm-haos`, `lxc-media` 구축<br>3. `RPi`(DNS, 관제, `Arcane`) 및 개조 스마트폰(`postmarketOS` + 50% 충전 제한 + `Arcane` 워커) 연결<br>4. `pve-ai`에 `R9700` 패스스루 추론 VM + 에이전트/Self-Hosted Runner VM 구축 및 GitOps 모노레포 가동<br>5. `OCI Ampere`에 `Dokploy` 설치 및 Tailscale 관리망 연결 |
| **Phase 2**<br>*(네트워크·NAS 도입)* | `UniFi Fiber` + `USW-Pro-XG-8-PoE` + `TrueNAS` 구축 시 | 1. UniFi 10G 백본 및 VLAN(10~50)·방화벽(DMZ 격리) 세팅<br>2. `TrueNAS` 구축(SSD 2베이 미러 + HDD 2베이 미러) 후 Proxmox에 10G NFS/iSCSI 스토리지 등록<br>3. Proxmox 내장 **`Move Storage`(라이브 스토리지 마이그레이션)** 클릭 한 번으로 `pve-test`에서 돌던 VM 디스크들을 **서비스 중단 없이 TrueNAS SSD 풀로 온라인 이동** |
| **Phase 3**<br>*(노트북 은퇴 합류)* | `pve-main` (HX AI 370) 은퇴 후 투입 시 | 1. `pve-main`(10G)에 Proxmox 설치 후 `pve-test` + `N100(QDevice)`와 HA 클러스터 결합<br>2. TrueNAS 공유 스토리지 덕분에 디스크 복사 시간 없이 **수 초 만에 코어 HA VM들을 `pve-main`으로 라이브 마이그레이션**<br>3. `pve-test`는 실시간 페일오버 대기 노드 겸 `Frigate(1660 Ti)`·온디맨드 `게임 서버`·샌드박스 노드로 역할 전환 완료 |
| **Phase 4**<br>*(미래 선택 사항)* | 향후 `kubeadm` + `KubeVirt` 도입 결정 시 | 1. 코어 서비스가 `pve-main`에서 안정적으로 도는 상태에서, 보조 노드인 **`pve-test`만 클러스터에서 분리해 베어메탈 `kubeadm` + `Cilium` + `KubeVirt` 파일럿 노드로 재설치**<br>2. 스토리지가 이미 TrueNAS(NFS/iSCSI)에 분리되어 있고 시크릿(`OpenBao` → `External Secrets Operator`)과 컨테이너 스펙(`Compose`)이 표준화되어 있으므로, `democratic-csi`를 붙여 비핵심 앱 → VM(`KubeVirt`) 순서로 검증하며 무중단 점진 전환 가능 |

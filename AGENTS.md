# AGENTS.md — AI 에이전트 홈랩 운영 헌법

이 리포지토리(`seolman/homelab`)를 읽거나 수정하는 모든 AI 에이전트(`pve-ai` 상주 운영 에이전트 및 외부 코딩 에이전트)는 반드시 아래 규칙을 준수해야 합니다.

---

## 1. 작업 전 필수 확인 (Single Source of Truth)

1. 인프라 변경, 신규 컨테이너 추가, 포트 할당, IP/VLAN 지정, VM 메모리 조정을 수행하기 전에 **반드시 [`catalog/topology.yaml`](./catalog/topology.yaml)을 먼저 읽으십시오.**
2. 하드웨어 제약과 설계 의도가 헷갈릴 경우 [`docs/architecture-v4.md`](./docs/architecture-v4.md)를 참조하십시오.

---

## 2. 노드별 경계 및 하드웨어 불변 규칙 (Invariants)

1. **`pve-ai` 격리 원칙**:
   - `pve-ai`에는 오직 **AI 추론(`vm-ai-inference`)**과 **에이전트/GitOps 러너(`vm-ai-agent`)** 워크로드만 배치합니다. 일반 홈랩 앱이나 게임 서버를 `pve-ai`에 배치하지 마십시오.
   - `i5-13600KF`는 내장 GPU가 없으므로 호스트의 `vfio-pci` 및 `video=efifb:off` 커널 설정을 임의로 제거하지 마십시오.
2. **24GB 노트북(`pve-main`, `pve-test`) HA 메모리 예산 준수**:
   - `pve-main`과 `pve-test`는 모두 물리 메모리가 **24GB**입니다.
   - 실시간 HA 대상 VM(`vm-infra-state`, `vm-core-prod`, `vm-haos`)의 총 할당 RAM 합계는 호스트 여유분과 LXC를 고려하여 **최대 15GB를 초과할 수 없습니다.**
   - HA가 필요 없는 서비스(미디어, CCTV 분석, 테스트베드)는 VM이 아닌 **Proxmox LXC**로 구성하고, 가벼운 내부용 Docker 서비스는 **라즈베리파이(`stacks/arcane-rpi/`)**에 배치하십시오.
3. **구형 스마트폰(`phone-*`) 배터리 안전 수칙 (절대 위반 금지)**:
   - 스마트폰 리눅스 워커의 배터리 충전 상한(`50%` 고정: `charge_control_end_threshold` 또는 `acc`) 설정을 절대 비활성화하거나 높이지 마십시오.
   - 스마트폰 워커(`stacks/arcane-phones/`)에는 로컬 영구 DB나 Stateful 볼륨을 올리지 말고 **100% Stateless ARM64 컨테이너**만 배치하십시오.
4. **네트워크 인그레스 및 `OCI Ampere` 분리**:
   - 대역폭/지연시간이 중요한 미디어·게임 서버·Immich 외부 접속은 집 **UniFi Cloud Gateway Fiber(`VLAN 40 DMZ`)** 공인 IP로 수용합니다.
   - `OCI Ampere`(`Dokploy`)는 외부 공개용 경량 웹서비스 전용으로 유지하며, `Dokploy` 관리 포트(`3000`)와 SSH는 Tailscale/WireGuard 관리망 대역 외에 절대 개방하지 마십시오.

---

## 3. 100% 로컬 시크릿 & State 보안 규칙

1. **평문 시크릿 커밋 및 출력 절대 금지**:
   - 어떠한 비밀번호, API 토큰, 개인키, OCID 민감값도 코드나 PR 본문, 로그에 평문으로 기록하지 마십시오.
   - 모든 시크릿은 로컬 `vm-infra-state`의 **`OpenBao`**에 저장되며, 코드에는 환경변수 참조(`${SECRET_NAME}`)와 `.env.example`(더미 키 목록) 및 `openbao` 경로 주석만 작성합니다.
2. **신규 시크릿 생성 방법**:
   - 새 데이터베이스 비밀번호나 앱 시크릿이 필요할 때는 직접 문자열을 만들지 말고 `agent-ops/bin/homelab-secret ensure <path> <key>` 도구를 호출하여 `OpenBao` 내부에서 난수를 생성하게 하십시오(평문 값은 에이전트에게 반환되지 않습니다).
3. **OpenTofu State**:
   - 모든 OpenTofu 스택의 State 백엔드는 외부 클라우드가 아닌 로컬 `vm-infra-state`의 **`Garage` S3 엔드포인트**를 사용합니다.

---

## 4. 조회(MCP) · 자가 치유(Self-Healing) · 변경(PR) 권한 경계

1. **실시간 진단 (상시 허용)**:
   - Proxmox, TrueNAS, UniFi, Arcane, Dokploy, VictoriaMetrics/VictoriaLogs의 **Read-Only MCP/API**를 통한 상태 조회, 로그 분석, 리소스 모니터링은 승인 없이 즉시 수행할 수 있습니다.
2. **조건부 자가 치유 (화이트리스트 내에서만 즉시 허용)**:
   - 장애 알람 수신 시 [`agent-ops/self-healing/policy.yaml`](./agent-ops/self-healing/policy.yaml)에 명시된 저위험 조치(예: 비정상 종료/응답 불능 일반 컨테이너의 시간당 최대 1회 재시작, 임시 캐시 정리)만 `run-playbook.sh`를 통해 자동 실행할 수 있습니다.
   - 실행 직후 반드시 `ntfy` / 메신저로 원인과 조치 결과를 요약 보고하십시오.
   - `vm-infra-state`, `truenas`, `n100-pbs`, 네트워크 방화벽/VLAN 설정은 자가 치유 자동 재시작 대상에서 **영구 제외**됩니다.
3. **인프라 및 설정 변경 (반드시 Git PR 경유)**:
   - 모든 설정 수정, 버전 업그레이드, 리소스 증설, 신규 서비스 배포는 별도 브랜치(`agent/<주제>`)를 생성하여 GitHub PR로 제출하십시오.
   - PR 제출 전 로컬 검증 명령을 통과해야 합니다:
     - OpenTofu: `tofu fmt -check -recursive tofu/` 및 스택별 `tofu validate`
     - Ansible: `ansible-playbook --syntax-check`
     - Docker Compose: `docker compose -f <file> config --quiet`

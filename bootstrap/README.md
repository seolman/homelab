# Layer 0 Bootstrap — 100% 로컬 시크릿(`OpenBao`) & IaC State(`Garage` S3)

외부 클라우드 스토리지에 의존하지 않으면서 **닭이 먼저냐 달걀이 먼저냐(Chicken-and-Egg)** 부트스트랩 순환 의존성을 피하기 위한 최하위 기반 계층(`vm-infra-state`, VMID `100`, IP `10.10.10.20`) 구성입니다.

## 초기 구축 순서 (최초 1회)

1. `pve-test`(추후 TrueNAS 10G SSD 공유 스토리지로 무중단 이동)에 최소 사양(2 vCPU, 1.5GB RAM, 16GB 디스크)의 Alpine/Debian VM(`vm-infra-state`, VMID `100`, `Start Order = 1`)을 생성합니다.
2. `bootstrap/infra-state/` 디렉토리를 복사하고 `docker compose up -d`로 기동합니다:
   - **`OpenBao` (`:8200`)**: 로컬 전용 시크릿 서버 (`bao operator init` 후 Unseal 키는 관리자 오프라인 금고 보관)
   - **`Garage` (`:3900`)**: 초경량 S3 호환 오브젝트 스토리지 (`tofu-state` 버킷 생성 후 OpenTofu 백엔드로 사용)
3. 즉시 `n100-pbs`의 Proxmox Backup Server에서 `VMID 100` 백업 스케줄을 등록합니다.

## 전체 재해 복구 (Cold Iron Recovery)

집 전체 초기화나 스토리지 교체 후 복구할 때:
1. Proxmox 호스트 부팅 후 `n100-pbs`에서 **`VMID 100 (vm-infra-state)` 하나만 먼저 복원(약 1분 소요)**합니다.
2. `10.10.10.20`에서 모든 OpenTofu State와 `OpenBao` 시크릿이 즉시 온라인 상태가 되므로, `tofu apply`와 `ansible-playbook`만으로 나머지 전체 인프라가 자동 재건됩니다.

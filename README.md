# Homelab IaC (v3)

Proxmox VE, K3s, Cloud(OCI, Backblaze B2) 환경을 관리하기 위한 3계층 IaC 모노레포입니다.

## 디렉토리 구조

```text
homelab/
├── terraform/      # [1계층] 인프라 프로비저닝 (Proxmox VE, OCI, B2)
│   ├── modules/    # 재사용 가능한 최소 모듈
│   └── stacks/     # 플랫폼별 독립 State (proxmox, cloud)
├── ansible/        # [2계층] OS 초기 설정 및 K3s 클러스터 부트스트랩
│   ├── inventories/
│   ├── playbooks/
│   └── roles/
└── kubernetes/     # [3계층] K3s 클러스터 GitOps (ArgoCD)
    ├── bootstrap/
    ├── clusters/
    ├── infra/
    └── apps/
```

## 부트스트랩 순서

1. **Terraform (`terraform/stacks/`)**: Proxmox VM, Cloud(OCI/B2) 리소스 프로비저닝
2. **Ansible (`ansible/`)**: OS 공통 설정 및 K3s 클러스터 설치
3. **Kubernetes (`kubernetes/`)**: ArgoCD 설치 후 `kubernetes/bootstrap/root-app.yaml` 적용

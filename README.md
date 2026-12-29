# AWS ECS Fargate + Terraform + GitHub Actions (OIDC) CI/CD

Terraform(IaC)으로 AWS 서버리스 컨테이너 인프라(ECR · ALB · ECS Fargate)를 코드화하여 구축하고, GitHub Actions와 AWS OIDC 무키(Keyless) 인증을 연동해 무중단 롤링 배포 파이프라인을 구현한 프로젝트입니다.

---

## 주요 특징

- **IaC 기반 인프라 자동화 (Terraform)**: 네트워크 보안 그룹, Amazon ECR, ALB, ECS Fargate 클러스터·서비스, IAM OIDC 역할까지 총 15개 AWS 리소스를 코드로 일괄 생성(`apply`) 및 정리(`destroy`)
- **Zero-Secret 무키 보안 인증 (AWS OIDC)**: 영구 AWS Access Key를 발급하지 않고, GitHub Actions OIDC 임시 자격 증명 및 **2026 GitHub 불변 주체 클레임(Immutable Subject Claims)**을 적용해 `main` 브랜치에서만 최소 권한 배포 허용
- **무중단 롤링 자동 배포 (GitHub Actions)**: `main` 브랜치의 애플리케이션 코드 변경 시 Docker 이미지 자동 빌드 → 커밋 해시(7자리) 태깅 및 ECR 푸시 → ECS 태스크 정의 갱신 및 무중단 롤링 업데이트 자동 수행
- **Terraform–CI/CD 상태 충돌(Drift) 방지**: `aws_ecs_service`에 `lifecycle { ignore_changes = [task_definition] }`을 적용해 인프라 코드와 애플리케이션 배포 생명주기를 안전하게 분리

---

## 기술 스택

| 영역 | 사용 기술 |
| :--- | :--- |
| **Container Platform** | Docker (Podman OCI 호환), Amazon ECR, Amazon ECS (Fargate), ALB |
| **IaC (Infrastructure as Code)** | Terraform (`hashicorp/aws ~> 5.0`) |
| **CI/CD** | GitHub Actions (`configure-aws-credentials@v4`, `amazon-ecr-login@v2`, `amazon-ecs-deploy-task-definition@v2`) |
| **Security & Auth** | AWS IAM OIDC (Keyless), 최소 권한 정책(Least Privilege), GitHub Secrets & Variables |
| **Application** | Amazon Linux 2023 + Apache (`httpd`) |

---

## 아키텍처 및 파이프라인 흐름

```text
[1. 인프라 프로비저닝 (IaC)]
Terraform (init → plan → apply)
  └─▶ AWS 리소스 일괄 생성 (SG, ECR, ALB/TG, ECS Fargate x2, CloudWatch Logs, IAM OIDC Role)

[2. 애플리케이션 자동 배포 (CI/CD)]
git push (main 브랜치, app/** 변경)
  ▼
GitHub Actions (.github/workflows/deploy.yml)
  ├─ 1) AWS OIDC 인증 (영구 키 없이 임시 토큰 발급)
  ├─ 2) Docker 이미지 빌드 & 커밋 해시(7자리) + latest 태깅
  ├─ 3) Amazon ECR 이미지 푸시
  └─ 4) ECS 태스크 정의 새 리비전 등록 & Fargate 무중단 롤링 업데이트
  ▼
ALB ──▶ ECS Fargate 태스크 (신규 버전 자동 반영)

[3. 리소스 회수]
Terraform (destroy) ──▶ 전체 AWS 리소스 일괄 삭제 (잔여 비용 0원)
```

---

## 디렉터리 구조

```text
aws-ecs-terraform-cicd/
├── .github/
│   └── workflows/
│       └── deploy.yml        # GitHub Actions CI/CD 자동 빌드·배포 워크플로우
├── app/
│   ├── Dockerfile            # Amazon Linux 2023 + Apache(httpd) 웹 컨테이너 정의
│   └── index.html            # 버전별 배포 검증용 웹 페이지 (V1 → V2)
├── terraform/
│   ├── providers.tf          # Terraform 및 AWS Provider 버전, 공통 태그 설정
│   ├── variables.tf          # 리전, 프로젝트명, 포트, 복제본 수 등 입력 변수 정의
│   ├── network.tf            # 기본 VPC·서브넷 참조 및 ALB/ECS 계층별 최소 권한 보안 그룹
│   ├── ecr.tf                # Amazon ECR 프라이빗 리포지토리 (AES-256 암호화, 푸시 시 스캔, force_delete)
│   ├── alb.tf                # Application Load Balancer, Target Group(헬스체크), HTTP(80) 리스너
│   ├── ecs.tf                # ECS 실행 역할, CloudWatch 로그 그룹, 클러스터, 태스크 정의, Fargate 서비스
│   ├── iam_oidc.tf           # GitHub OIDC 공급자 및 main 브랜치 전용 최소 권한 IAM 배포 역할
│   └── outputs.tf            # ALB DNS, ECR URI, ECS 클러스터/서비스명, OIDC Role ARN 출력
├── .gitignore                # *.tfstate, *.tfvars, .terraform/, 키 파일 등 민감·임시 파일 커밋 차단
└── README.md                 # 프로젝트 문서
```

---

## 보안 및 형상관리 설계

1. **민감 데이터 하드코딩 금지**
   - AWS Access Key / Secret Key를 저장소와 GitHub Secrets 어디에도 저장하지 않고 **AWS IAM OIDC**를 사용합니다.
   - IAM Role ARN은 GitHub `Secrets`(`AWS_ROLE_ARN`), 리전 및 리소스 식별자는 GitHub `Variables`로 분리 관리합니다.
   - `.gitignore`를 통해 Terraform 상태 파일(`*.tfstate`), 변수 값 파일(`*.tfvars`), 로컬 키 파일(`.env`, `*.pem`)의 커밋을 원천 차단합니다.
2. **네트워크 및 IAM 최소 권한 원칙**
   - ECS 태스크 보안 그룹(`ecs-cicd-ecs-sg`)은 외부 직접 접근을 차단하고 ALB 보안 그룹(`ecs-cicd-alb-sg`)에서 유입되는 HTTP(80) 트래픽만 허용합니다.
   - GitHub Actions IAM 역할은 `ecr:PutImage`, `ecs:RegisterTaskDefinition`, `ecs:UpdateService`, `iam:PassRole`(ECS 실행 역할 한정) 등 배포에 필요한 최소 권한만 부여했습니다.

---

## 실행 및 정리 방법

### 1. 인프라 구축 (Terraform)
```bash
cd terraform
terraform init
terraform plan
terraform apply
```

### 2. GitHub Repository 설정 (`Settings → Secrets and variables → Actions`)
- **Secrets**: `AWS_ROLE_ARN` (`terraform output -raw github_actions_role_arn` 값)
- **Variables**: `AWS_REGION`, `ECR_REPOSITORY`, `ECS_CLUSTER`, `ECS_SERVICE`, `ECS_TASK_FAMILY`, `CONTAINER_NAME`

### 3. 자동 배포 실행
`app/index.html` 또는 `app/Dockerfile`을 수정한 뒤 `main` 브랜치에 푸시하면 GitHub Actions가 자동으로 빌드·배포를 수행합니다.
```bash
git add app/
git commit -m "feat: update web application"
git push origin main
```

### 4. 전체 리소스 정리 (과금 방지)
```bash
cd terraform
terraform destroy
```
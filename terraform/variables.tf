variable "aws_region" {
  description = "AWS 리전"
  type        = string
  default     = "ap-northeast-2"
}

variable "project_name" {
  description = "프로젝트 리소스 접두사"
  type        = string
  default     = "ecs-cicd"
}

variable "ecr_repo_name" {
  description = "Amazon ECR 리포지토리 이름"
  type        = string
  default     = "ecs-web-app"
}

variable "container_name" {
  description = "ECS 태스크 정의 컨테이너 이름"
  type        = string
  default     = "myweb"
}

variable "container_port" {
  description = "컨테이너 서비스 포트"
  type        = number
  default     = 80
}

variable "desired_count" {
  description = "ECS Fargate 태스크 복제본 수"
  type        = number
  default     = 2
}

variable "github_repo" {
  description = "OIDC 연동을 허용할 GitHub 저장소 (owner/repo)"
  type        = string
  default     = "Turtree/aws-ecs-terraform-cicd"
}
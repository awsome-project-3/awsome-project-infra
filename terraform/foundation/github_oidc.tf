# GitHub Actions용 AWS 인증 (Access Key 없이 임시 자격 증명 사용)
# 이 파일에서 만드는 것: PR에서 terraform plan만 실행하는 읽기 전용 역할, 백엔드 이미지 업로드 역할

locals {
  account_id  = data.aws_caller_identity.current.account_id
  name_prefix = "${var.project}-${var.env}"

  state_bucket_arn = "arn:aws:s3:::${var.project}-tfstate-${local.account_id}"

  # GitHub이 발급하는 토큰의 sub 값
  # 이름과 고유 ID를 함께 확인하므로 같은 이름의 저장소를 새로 만들어도 통과 불가
  infra_repo_sub = join("/", [
    "repo:${var.github_org.name}@${var.github_org.id}",
    "${var.github_infra_repo.name}@${var.github_infra_repo.id}",
  ])
}

# 1. GitHub OIDC 공급자: 계정에 이미 있는 것을 조회만 함 (D-013)
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"

  lifecycle {
    postcondition {
      condition     = contains(self.client_id_list, "sts.amazonaws.com")
      error_message = "기존 GitHub OIDC 공급자의 대상(audience)에 sts.amazonaws.com이 없음."
    }
  }
}

# 2. 신뢰 조건: 누가 이 역할을 쓸 수 있는가
data "aws_iam_policy_document" "tf_plan_trust" {
  statement {
    sid     = "GitHubPullRequestOnly"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # 인프라 저장소의 PR에서 실행된 워크플로만 허용
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${local.infra_repo_sub}:pull_request"]
    }
  }
}

# 3. plan 역할
resource "aws_iam_role" "tf_plan" {
  name                 = "${local.name_prefix}-tf-plan"
  description          = "Terraform plan from infra repository pull requests (read only)"
  assume_role_policy   = data.aws_iam_policy_document.tf_plan_trust.json
  max_session_duration = 3600
}

# 4. 권한: AWS 관리형 읽기 전용 정책
resource "aws_iam_role_policy_attachment" "tf_plan_read_only" {
  role       = aws_iam_role.tf_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# 5. 차단: 읽기 전용 정책이 허용하는 것 중 plan에 필요 없는 "데이터 내용" 읽기 거부
data "aws_iam_policy_document" "tf_plan_guardrail" {
  # S3 파일은 AWSome 상태 파일만 읽기 가능
  statement {
    sid    = "DenyObjectReadExceptState"
    effect = "Deny"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
    ]
    not_resources = ["${local.state_bucket_arn}/${var.env}/*"]
  }

  # 타 프로젝트 버킷의 파일 목록 조회 거부
  statement {
    sid    = "DenyListOtherBuckets"
    effect = "Deny"
    actions = [
      "s3:ListBucket",
      "s3:ListBucketVersions",
    ]
    not_resources = ["arn:aws:s3:::${var.project}-*"]
  }

  # 비밀값, 로그, DB·큐 데이터 읽기 거부
  statement {
    sid    = "DenySecretAndDataRead"
    effect = "Deny"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:BatchGetSecretValue",
      "logs:GetLogEvents",
      "logs:FilterLogEvents",
      "logs:StartQuery",
      "logs:GetQueryResults",
      "dynamodb:GetItem",
      "dynamodb:BatchGetItem",
      "dynamodb:Query",
      "dynamodb:Scan",
      "sqs:ReceiveMessage",
    ]
    resources = ["*"]
  }

  # 파라미터 값 읽기 거부 (AWS가 공개하는 /aws/service/* 는 예외)
  statement {
    sid    = "DenyParameterRead"
    effect = "Deny"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:GetParametersByPath",
      "ssm:GetParameterHistory",
    ]
    not_resources = ["arn:aws:ssm:*::parameter/aws/service/*"]
  }
}

resource "aws_iam_role_policy" "tf_plan_guardrail" {
  name   = "deny-sensitive-read"
  role   = aws_iam_role.tf_plan.id
  policy = data.aws_iam_policy_document.tf_plan_guardrail.json
}

# 6. 백엔드 CI 역할: develop 브랜치에서 이미지 업로드만 가능
data "aws_iam_policy_document" "backend_ci_trust" {
  statement {
    sid     = "GitHubDevelopOnly"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [join("/", [
        "repo:${var.github_org.name}@${var.github_org.id}",
        "${var.github_backend_repo.name}@${var.github_backend_repo.id}:ref:refs/heads/develop",
      ])]
    }
  }
}

resource "aws_iam_role" "backend_ci" {
  name                 = "${local.name_prefix}-backend-ci"
  description          = "Backend image push from develop branch"
  assume_role_policy   = data.aws_iam_policy_document.backend_ci_trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "backend_ci" {
  # ECR 로그인 토큰 발급은 저장소 단위 제한을 지원하지 않음
  statement {
    sid       = "EcrLogin"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  # 이미지 업로드와 업로드 전 비교만 허용, 삭제 권한 없음
  statement {
    sid    = "PushImages"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = [for repo in aws_ecr_repository.main : repo.arn]
  }

  # RAG Lambda 1개의 코드 갱신과 갱신 완료 확인. 설정 변경, 실행, 삭제는 불가
  statement {
    sid    = "UpdateRagLambdaCode"
    effect = "Allow"
    actions = [
      "lambda:GetFunction",
      "lambda:GetFunctionConfiguration",
      "lambda:UpdateFunctionCode",
    ]
    resources = ["arn:aws:lambda:${var.region}:${local.account_id}:function:${local.name_prefix}-rag-ingest"]
  }
}

resource "aws_iam_role_policy" "backend_ci" {
  name   = "ecr-push"
  role   = aws_iam_role.backend_ci.id
  policy = data.aws_iam_policy_document.backend_ci.json
}

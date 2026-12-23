# 프론트 저장소의 GitHub Actions가 사용하는 배포 역할
# develop 브랜치에서만 사용 가능, 권한은 파일 업로드와 캐시 무효화로 한정

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

data "aws_iam_policy_document" "deploy_trust" {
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
        "${var.github_frontend_repo.name}@${var.github_frontend_repo.id}:ref:refs/heads/develop",
      ])]
    }
  }
}

resource "aws_iam_role" "deploy" {
  name                 = "${local.name_prefix}-frontend-deploy"
  description          = "Frontend deploy from develop branch (S3 upload and cache invalidation)"
  assume_role_policy   = data.aws_iam_policy_document.deploy_trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "deploy" {
  # aws s3 sync가 변경 파일을 비교할 때 필요
  statement {
    sid       = "ListFrontendBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.frontend.arn]
  }

  # 업로드만 허용, 삭제 권한 없음
  statement {
    sid       = "UploadFrontendFiles"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.frontend.arn}/*"]
  }

  statement {
    sid    = "InvalidateFrontendCache"
    effect = "Allow"
    actions = [
      "cloudfront:CreateInvalidation",
      "cloudfront:GetInvalidation",
    ]
    resources = [aws_cloudfront_distribution.frontend.arn]
  }
}

resource "aws_iam_role_policy" "deploy" {
  name   = "frontend-deploy"
  role   = aws_iam_role.deploy.id
  policy = data.aws_iam_policy_document.deploy.json
}

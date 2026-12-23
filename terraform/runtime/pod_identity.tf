# 파드별 AWS 권한 (EKS Pod Identity)
# 노드 전체가 아니라 지정한 서비스 계정의 파드에만 권한 부여

locals {
  # 서비스 계정 이름은 6단계 gitops 설정과 같아야 함. ebs-csi는 애드온 설정에서 연결
  pod_service_accounts = {
    api              = { namespace = "awsome", service_account = "api" }
    alb-controller   = { namespace = "kube-system", service_account = "aws-load-balancer-controller" }
    external-secrets = { namespace = "external-secrets", service_account = "external-secrets" }
    grafana          = { namespace = "monitoring", service_account = "grafana" }
  }

  content_bucket_arn = "arn:aws:s3:::${local.foundation.content_bucket_name}"
  elb_arn_prefix     = "arn:aws:elasticloadbalancing:${var.region}:${data.aws_caller_identity.current.account_id}"
}

# 1. 역할과 서비스 계정 연결
data "aws_iam_policy_document" "pod_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "pod" {
  for_each = toset(concat(keys(local.pod_service_accounts), ["ebs-csi"]))

  name               = "${local.name_prefix}-pod-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.pod_trust.json
}

resource "aws_eks_pod_identity_association" "pod" {
  for_each = local.pod_service_accounts

  cluster_name    = aws_eks_cluster.main.name
  namespace       = each.value.namespace
  service_account = each.value.service_account
  role_arn        = aws_iam_role.pod[each.key].arn
}

# 2. API: 학습 자료 읽기·업로드, Titan 임베딩, 관리자 화면용 지표 읽기
data "aws_iam_policy_document" "api" {
  statement {
    sid       = "ContentObjects"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${local.content_bucket_arn}/raw/*"]
  }

  statement {
    sid       = "ContentList"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [local.content_bucket_arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["raw/*"]
    }
  }

  statement {
    sid       = "TitanEmbedding"
    effect    = "Allow"
    actions   = ["bedrock:InvokeModel"]
    resources = ["arn:aws:bedrock:${var.region}::foundation-model/amazon.titan-embed-text-v2:0"]
  }

  # CloudWatch 지표 조회는 리소스 단위 제한을 지원하지 않음 (숫자 지표만, 로그 내용은 불가)
  statement {
    sid       = "ReadMetrics"
    effect    = "Allow"
    actions   = ["cloudwatch:GetMetricData", "cloudwatch:ListMetrics"]
    resources = ["*"]
  }

  # 알람 이름, 조건, 상태 변화만 조회. 생성·변경·삭제 불가
  statement {
    sid       = "ReadAlarms"
    effect    = "Allow"
    actions   = ["cloudwatch:DescribeAlarms", "cloudwatch:DescribeAlarmHistory"]
    resources = ["arn:aws:cloudwatch:${var.region}:${data.aws_caller_identity.current.account_id}:alarm:*"]
  }
}

resource "aws_iam_role_policy" "api" {
  name   = "api"
  role   = aws_iam_role.pod["api"].id
  policy = data.aws_iam_policy_document.api.json
}

# 3. Grafana: AWS 지표 그래프용. 숫자 지표만 읽고 로그 내용은 볼 수 없음 (D-015)
data "aws_iam_policy_document" "grafana" {
  # CloudWatch 지표 조회는 리소스 단위 제한을 지원하지 않음
  statement {
    sid       = "ReadMetrics"
    effect    = "Allow"
    actions   = ["cloudwatch:GetMetricData", "cloudwatch:ListMetrics"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "grafana" {
  name   = "grafana"
  role   = aws_iam_role.pod["grafana"].id
  policy = data.aws_iam_policy_document.grafana.json
}

# 4. External Secrets: AWSome 보관함 4개만 읽기
data "aws_iam_policy_document" "external_secrets" {
  statement {
    sid       = "ReadAwsomeSecrets"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    resources = values(local.foundation.secret_arns)
  }
}

resource "aws_iam_role_policy" "external_secrets" {
  name   = "read-secrets"
  role   = aws_iam_role.pod["external-secrets"].id
  policy = data.aws_iam_policy_document.external_secrets.json
}

# 4. EBS CSI: 파드용 디스크 생성·연결 (AWS 관리형 정책)
resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.pod["ebs-csi"].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEBSCSIDriverPolicyV2"
}

# 5. ALB 컨트롤러
# 공식 정책(v3.8.0)에서 필요한 것만 남기고, 변경 권한은 AWSome ALB로 제한 (같은 계정의 타 프로젝트 보호)
# - Ingress에 load-balancer-name = awsome-prod-alb 지정 필수
# - 보안 그룹은 Terraform이 만든 것을 사용하므로 보안 그룹 변경 권한 제외
data "aws_iam_policy_document" "alb_controller" {
  statement {
    sid    = "Describe"
    effect = "Allow"
    actions = [
      "ec2:DescribeAccountAttributes",
      "ec2:DescribeAddresses",
      "ec2:DescribeAvailabilityZones",
      "ec2:DescribeInstances",
      "ec2:DescribeInternetGateways",
      "ec2:DescribeNetworkInterfaces",
      "ec2:DescribeRouteTables",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSubnets",
      "ec2:DescribeTags",
      "ec2:DescribeVpcs",
      "ec2:GetSecurityGroupsForVpc",
      "elasticloadbalancing:Describe*",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "ServiceLinkedRole"
    effect    = "Allow"
    actions   = ["iam:CreateServiceLinkedRole"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "iam:AWSServiceName"
      values   = ["elasticloadbalancing.amazonaws.com"]
    }
  }

  # 생성: 이 클러스터 이름의 태그를 붙일 때만 허용
  statement {
    sid    = "CreateTagged"
    effect = "Allow"
    actions = [
      "elasticloadbalancing:CreateLoadBalancer",
      "elasticloadbalancing:CreateTargetGroup",
    ]
    resources = [
      "${local.elb_arn_prefix}:loadbalancer/app/${local.name_prefix}-*",
      "${local.elb_arn_prefix}:targetgroup/k8s-*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/elbv2.k8s.aws/cluster"
      values   = ["${local.name_prefix}-eks"]
    }
  }

  statement {
    sid     = "TagOnCreate"
    effect  = "Allow"
    actions = ["elasticloadbalancing:AddTags"]
    resources = [
      "${local.elb_arn_prefix}:loadbalancer/app/${local.name_prefix}-*",
      "${local.elb_arn_prefix}:targetgroup/k8s-*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/elbv2.k8s.aws/cluster"
      values   = ["${local.name_prefix}-eks"]
    }

    condition {
      test     = "StringEquals"
      variable = "elasticloadbalancing:CreateAction"
      values   = ["CreateLoadBalancer", "CreateTargetGroup"]
    }
  }

  # 변경·삭제: 이 클러스터 태그가 붙은 리소스만 허용
  statement {
    sid    = "ManageOwned"
    effect = "Allow"
    actions = [
      "elasticloadbalancing:AddTags",
      "elasticloadbalancing:DeleteLoadBalancer",
      "elasticloadbalancing:DeleteTargetGroup",
      "elasticloadbalancing:DeregisterTargets",
      "elasticloadbalancing:ModifyLoadBalancerAttributes",
      "elasticloadbalancing:ModifyTargetGroup",
      "elasticloadbalancing:ModifyTargetGroupAttributes",
      "elasticloadbalancing:RegisterTargets",
      "elasticloadbalancing:RemoveTags",
      "elasticloadbalancing:SetIpAddressType",
      "elasticloadbalancing:SetSecurityGroups",
      "elasticloadbalancing:SetSubnets",
    ]
    resources = [
      "${local.elb_arn_prefix}:loadbalancer/app/${local.name_prefix}-*",
      "${local.elb_arn_prefix}:targetgroup/k8s-*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/elbv2.k8s.aws/cluster"
      values   = ["${local.name_prefix}-eks"]
    }
  }

  # 리스너와 규칙: AWSome ALB에 속한 것만 허용
  statement {
    sid    = "ManageListeners"
    effect = "Allow"
    actions = [
      "elasticloadbalancing:AddTags",
      "elasticloadbalancing:CreateListener",
      "elasticloadbalancing:CreateRule",
      "elasticloadbalancing:DeleteListener",
      "elasticloadbalancing:DeleteRule",
      "elasticloadbalancing:ModifyListener",
      "elasticloadbalancing:ModifyListenerAttributes",
      "elasticloadbalancing:ModifyRule",
      "elasticloadbalancing:RemoveTags",
      "elasticloadbalancing:SetRulePriorities",
    ]
    resources = [
      "${local.elb_arn_prefix}:listener/app/${local.name_prefix}-*",
      "${local.elb_arn_prefix}:listener-rule/app/${local.name_prefix}-*",
    ]
  }

  statement {
    sid       = "CreateListenerOnOwnedAlb"
    effect    = "Allow"
    actions   = ["elasticloadbalancing:CreateListener"]
    resources = ["${local.elb_arn_prefix}:loadbalancer/app/${local.name_prefix}-*"]
  }
}

resource "aws_iam_role_policy" "alb_controller" {
  name   = "alb-controller"
  role   = aws_iam_role.pod["alb-controller"].id
  policy = data.aws_iam_policy_document.alb_controller.json
}

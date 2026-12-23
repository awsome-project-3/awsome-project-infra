# CloudWatch 알람: AWS 서비스 이상 감지. 상태는 관리자 화면에 표시, 알림 발송은 확장
# 설명은 "이름 | 조건 | 단위" 형식. 백엔드가 나눠서 화면에 표시

data "aws_lb" "api" {
  count = var.enable_alb_alarms ? 1 : 0
  name  = "${local.name_prefix}-alb"
}

data "aws_lb_target_group" "api" {
  count = var.enable_alb_alarms ? 1 : 0

  tags = {
    "elbv2.k8s.aws/cluster"    = aws_eks_cluster.main.name
    "ingress.k8s.aws/stack"    = "awsome/api"
    "ingress.k8s.aws/resource" = "awsome/api-api:http"
  }
}

locals {
  alb_dimensions = var.enable_alb_alarms ? {
    LoadBalancer = data.aws_lb.api[0].arn_suffix
    TargetGroup  = data.aws_lb_target_group.api[0].arn_suffix
  } : {}

  alb_alarms = var.enable_alb_alarms ? {
    alb-5xx = {
      description = "API 5xx 오류 | 5분 동안 10건 이상 | 건"
      namespace   = "AWS/ApplicationELB", metric = "HTTPCode_Target_5XX_Count", statistic = "Sum"
      operator    = "GreaterThanOrEqualToThreshold", threshold = 10, period = 300, periods = 1
      dimensions  = local.alb_dimensions, missing = "notBreaching"
    }
    alb-no-healthy-target = {
      description = "ALB 정상 대상 없음 | 1대 미만 2분 | 대"
      namespace   = "AWS/ApplicationELB", metric = "HealthyHostCount", statistic = "Minimum"
      operator    = "LessThanThreshold", threshold = 1, period = 60, periods = 2
      dimensions  = local.alb_dimensions, missing = "breaching"
    }
  } : {}

  alarms = merge(local.alb_alarms, {
    rds-cpu = {
      description = "RDS CPU | 80% 초과 10분 | %"
      namespace   = "AWS/RDS", metric = "CPUUtilization", statistic = "Average"
      operator    = "GreaterThanThreshold", threshold = 80, period = 300, periods = 2
      dimensions  = { DBInstanceIdentifier = aws_db_instance.main.identifier }, missing = "missing"
    }
    rds-storage = {
      description = "RDS 남은 저장 공간 | 5GB 미만 | GB"
      namespace   = "AWS/RDS", metric = "FreeStorageSpace", statistic = "Minimum"
      operator    = "LessThanThreshold", threshold = 5 * 1024 * 1024 * 1024, period = 300, periods = 1
      dimensions  = { DBInstanceIdentifier = aws_db_instance.main.identifier }, missing = "missing"
    }
    lambda-errors = {
      description = "RAG Lambda 오류 | 5분 동안 1건 이상 | 건"
      namespace   = "AWS/Lambda", metric = "Errors", statistic = "Sum"
      operator    = "GreaterThanOrEqualToThreshold", threshold = 1, period = 300, periods = 1
      dimensions  = { FunctionName = aws_lambda_function.rag.function_name }, missing = "notBreaching"
    }
    lambda-duration = {
      description = "RAG Lambda 실행 시간 | 12분 초과 | ms"
      namespace   = "AWS/Lambda", metric = "Duration", statistic = "Maximum"
      operator    = "GreaterThanThreshold", threshold = 720000, period = 300, periods = 1
      dimensions  = { FunctionName = aws_lambda_function.rag.function_name }, missing = "notBreaching"
    }
  })
}

resource "aws_cloudwatch_metric_alarm" "main" {
  for_each = local.alarms

  alarm_name          = "${local.name_prefix}-${each.key}"
  alarm_description   = each.value.description
  namespace           = each.value.namespace
  metric_name         = each.value.metric
  statistic           = each.value.statistic
  comparison_operator = each.value.operator
  threshold           = each.value.threshold
  period              = each.value.period
  evaluation_periods  = each.value.periods
  dimensions          = each.value.dimensions
  treat_missing_data  = each.value.missing
}

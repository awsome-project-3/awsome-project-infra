# RDS PostgreSQL (pgvector 사용)

# 서브넷 그룹: AZ 2개 필수. Multi-AZ 전환 시 재구성 불필요 (D-006)
resource "aws_db_subnet_group" "main" {
  name       = "${local.name_prefix}-rds"
  subnet_ids = local.foundation.data_subnet_ids
}

resource "aws_db_instance" "main" {
  identifier = "${local.name_prefix}-rds"

  # 로컬 기준 DB와 같은 버전. 버전 변경은 코드로만 진행
  engine                     = "postgres"
  engine_version             = "17.12"
  auto_minor_version_upgrade = false

  instance_class    = var.rds_instance_class
  storage_type      = "gp3"
  allocated_storage = 20
  storage_encrypted = true
  multi_az          = var.rds_multi_az

  db_name = var.project

  # 관리자 비밀번호는 RDS가 Secrets Manager에 만들고 주기적으로 교체 (Terraform state에 저장되지 않음)
  # 앱은 별도 DB 계정을 사용하므로 교체 영향 없음
  username                    = "${var.project}_admin"
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false

  # 서울 시간 기준 백업 03:00~04:00, 점검 월요일 04:30~05:30
  backup_retention_period = 7
  backup_window           = "18:00-19:00"
  maintenance_window      = "sun:19:30-sun:20:30"
  copy_tags_to_snapshot   = true

  # 종료 시 데이터 보존: 삭제 방지 해제가 필요하고, 삭제할 때 최종 스냅샷 생성
  deletion_protection       = var.rds_deletion_protection
  skip_final_snapshot       = false
  final_snapshot_identifier = var.rds_final_snapshot_name
}

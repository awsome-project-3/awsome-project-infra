## 작업 내용

-
-


## 변경 사항

-
-
-


## 검증

**적용 결과**

- [ ] 로컬 기동 확인
- [ ] 변경 API 동작 확인

**권한 테스트**
| 구분 | 작업 | 기대 | 결과 |
|---|---|---|---|
| 리소스 조회 | `ec2:DescribeVpcs`, `iam:GetRole` | 허용 | ✅ `allowed` |
| state 읽기 | `s3:GetObject` | 허용 | ✅ `allowed` |
| 리소스 생성 | `ec2:RunInstances`, `iam:CreateRole` | 거부 | ✅ `implicitDeny` |
| state 쓰기·삭제 | `s3:PutObject`, `s3:DeleteObject` | 거부 | ✅ `implicitDeny` |
| 비밀값 읽기 | `secretsmanager:GetSecretValue`, `ssm:GetParameter` | 거부 | ✅ `explicitDeny` |
| 로그 읽기 | `logs:FilterLogEvents` | 거부 | ✅ `explicitDeny` |
| AWSome 외 버킷 파일 읽기 | `s3:GetObject` | 거부 | ✅ `explicitDeny` |

## 참고 사항


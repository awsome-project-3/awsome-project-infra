# Secrets Manager의 비밀 헤더 값을 CloudFront KeyValueStore로 복사 (D-014)
# 실행 시점: 최초 연결 때, 값을 교체했을 때. 값은 화면에 출력하지 않음

$ErrorActionPreference = 'Stop'
$arn = terraform "-chdir=$PSScriptRoot" output -raw origin_secret_store_arn
if ($LASTEXITCODE -or -not $arn) { throw 'terraform output 조회 실패' }

$value = aws secretsmanager get-secret-value --region ap-northeast-2 --secret-id awsome-prod-origin-verify-key --query SecretString --output text
if ($LASTEXITCODE -or -not $value) { throw '비밀값 조회 실패: awsome-prod-origin-verify-key' }

$etag = aws cloudfront-keyvaluestore describe-key-value-store --kvs-arn $arn --query ETag --output text
if ($LASTEXITCODE) { throw 'KeyValueStore 조회 실패' }

aws cloudfront-keyvaluestore put-key --kvs-arn $arn --if-match $etag --key origin-verify --value $value.Trim() --query ItemCount --output text | Out-Null
if ($LASTEXITCODE) { throw 'KeyValueStore 저장 실패' }
'저장 완료. 전 세계 반영까지 몇 초 걸림'

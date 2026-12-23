# Argo CD 최초 설치. 이후 변경은 develop 병합으로 자동 반영
# 실행 전 준비: terraform apply 완료, Secrets Manager 보관함 4개에 값 저장, gitops 코드가 develop에 병합된 상태
# 계정 ID가 든 값은 레포에 쓰지 않고 terraform output에서 읽어 클러스터에만 저장

$ErrorActionPreference = 'Stop'
$root = Resolve-Path "$PSScriptRoot/../../.."
$region = 'ap-northeast-2'
$cluster = 'awsome-prod-eks'
$chartVersion = '10.20.13'

function Read-Output($layer, $name) {
  $value = terraform "-chdir=$root/terraform/$layer" output -raw $name
  if ($LASTEXITCODE -or -not $value) { throw "terraform output 조회 실패: $layer/$name" }
  $value
}

# 1. 비밀값이 모두 저장됐는지 확인
foreach ($name in 'db-url', 'jwt-key', 'openai-key', 'origin-verify-key') {
  $count = aws secretsmanager list-secret-version-ids --region $region --secret-id "awsome-prod-$name" --query 'length(Versions)' --output text
  if ($LASTEXITCODE -or $count -eq '0') { throw "비밀값이 비어 있음: awsome-prod-$name" }
}

# 2. 다른 클러스터에 설치하지 않도록 전용 접속 설정 사용
$env:KUBECONFIG = Join-Path ([IO.Path]::GetTempPath()) "$cluster.kubeconfig"
aws eks update-kubeconfig --region $region --name $cluster --kubeconfig $env:KUBECONFIG | Out-Null
if ($LASTEXITCODE) { throw '클러스터 접속 설정 실패' }

# 3. Argo CD 설치. PC에 등록된 다른 Helm 저장소의 영향을 받지 않도록 임시 설정 사용
$env:HELM_REPOSITORY_CONFIG = Join-Path ([IO.Path]::GetTempPath()) 'awsome-helm/repositories.yaml'
$env:HELM_REPOSITORY_CACHE = Join-Path ([IO.Path]::GetTempPath()) 'awsome-helm/cache'
helm upgrade --install argocd argo-cd --repo https://argoproj.github.io/argo-helm --version $chartVersion `
  --namespace argocd --create-namespace --values "$PSScriptRoot/values.yaml" --wait --timeout 5m
if ($LASTEXITCODE) { throw 'Argo CD 설치 실패' }

# 4. 루트 앱 등록: 여기서부터 나머지를 Argo CD가 배포
$app = Get-Content "$PSScriptRoot/../root-app.json" -Raw | ConvertFrom-Json
$values = @{
  accountId          = (Read-Output 'runtime' 'rds_admin_secret_arn').Split(':')[4]
  vpcId              = Read-Output 'foundation' 'vpc_id'
  contentBucket      = Read-Output 'foundation' 'content_bucket_name'
  albSecurityGroupId = Read-Output 'runtime' 'alb_security_group_id'
}
$app.spec.source.helm.parameters = @($values.Keys | Sort-Object | ForEach-Object { @{ name = $_; value = $values[$_]; forceString = $true } })
$app | ConvertTo-Json -Depth 10 | kubectl apply -f -
if ($LASTEXITCODE) { throw '루트 앱 등록 실패' }

# Grafana 로그인 비밀번호 생성. 모니터링을 병합하기 전에 1회 실행
# 비밀번호는 무작위로 만들어 클러스터에만 저장 (파일과 화면에 남기지 않음)

$ErrorActionPreference = 'Stop'
$env:KUBECONFIG = Join-Path ([IO.Path]::GetTempPath()) 'awsome-prod-eks.kubeconfig'
aws eks update-kubeconfig --region ap-northeast-2 --name awsome-prod-eks --kubeconfig $env:KUBECONFIG | Out-Null
if ($LASTEXITCODE) { throw '클러스터 접속 설정 실패' }

if (kubectl get secret grafana-login -n monitoring --ignore-not-found -o name) {
  Write-Host 'Grafana 비밀번호가 이미 있음. 변경하지 않음'
  exit 0
}

$chars = [char[]]'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
$password = -join (1..24 | ForEach-Object { $chars[[Security.Cryptography.RandomNumberGenerator]::GetInt32($chars.Length)] })
$encode = { param($text) [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($text)) }

# 명령어 기록에 남지 않도록 표준 입력으로 전달
@{
  apiVersion = 'v1'
  kind       = 'List'
  items      = @(
    @{ apiVersion = 'v1'; kind = 'Namespace'; metadata = @{ name = 'monitoring' } }
    @{
      apiVersion = 'v1'; kind = 'Secret'
      metadata   = @{ name = 'grafana-login'; namespace = 'monitoring' }
      data       = @{ 'admin-user' = & $encode 'admin'; 'admin-password' = & $encode $password }
    }
  )
} | ConvertTo-Json -Depth 6 | kubectl apply -f -
if ($LASTEXITCODE) { throw 'Grafana 비밀번호 저장 실패' }

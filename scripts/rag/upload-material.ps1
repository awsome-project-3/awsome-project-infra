# 새 학습 자료를 등록하고 S3에 업로드. 이후 청크·임베딩·저장은 RAG Lambda가 자동 처리
# S3에 파일만 올리면 DB에 등록되지 않은 자료라 처리되지 않으므로 이 스크립트 사용
#
# 예: ./upload-material.ps1 -File C:\자료\vpc.html -Title 'VPC 피어링' -Chapter 1 -Section 2

param(
  [Parameter(Mandatory)] [string] $File,    # HTML 또는 PDF
  [Parameter(Mandatory)] [string] $Title,
  [Parameter(Mandatory)] [int] $Chapter,    # 단원 번호 (1~4)
  [Parameter(Mandatory)] [int] $Section,    # 단원 안의 섹션 순서
  [string] $SourceUrl = '',
  [int] $AdminUserId = 6
)

$ErrorActionPreference = 'Stop'
$path = Resolve-Path $File
$types = @{ '.html' = 'text/html; charset=utf-8'; '.pdf' = 'application/pdf' }
$type = $types[[IO.Path]::GetExtension($path).ToLower()]
if (-not $type) { throw 'HTML과 PDF만 지원' }

$env:KUBECONFIG = Join-Path ([IO.Path]::GetTempPath()) 'awsome-prod-eks.kubeconfig'
aws eks update-kubeconfig --region ap-northeast-2 --name awsome-prod-eks --kubeconfig $env:KUBECONFIG | Out-Null
if ($LASTEXITCODE) { throw '클러스터 접속 설정 실패' }

$code = @"
import base64, json, sys
from app.core.rag_config import get_settings
from app.db.session import get_session_factory
from app.domains.rag import repository as repo
from app.domains.rag.pipeline.embedding import build_embedder
from app.domains.rag.pipeline.storage import build_storage
from app.domains.rag.service import DocumentInput, IngestionService
r = json.load(sys.stdin)
cfg, sf = get_settings(), get_session_factory()
with sf() as s:
    course = repo.get_course_id(s, cfg.rag_course_code)
    place = repo.resolve_task(s, course, r['chapter'], r['section'])
if place is None:
    sys.exit('해당 단원과 섹션이 없음')
doc = DocumentInput(course_id=course, document_type='LEARNING_MATERIAL', title=r['title'], source_type='UPLOAD', source_url=r['url'] or None, chapter_id=place[0], section_id=place[1])
if r.get('check'):
    print('확인 완료', place)
else:
    out = IngestionService(sf, build_storage(cfg), build_embedder(cfg), cfg).register_and_upload(doc, base64.b64decode(r['data']), r['name'], r['admin'], r['type'])
    print('등록 완료' if out.created else '이미 등록된 자료', out.s3_key)
"@
$b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($code))
@{
  title = $Title; chapter = $Chapter; section = $Section; url = $SourceUrl; admin = $AdminUserId
  name = [IO.Path]::GetFileName($path); type = $type; data = [Convert]::ToBase64String([IO.File]::ReadAllBytes($path))
} | ConvertTo-Json -Compress | kubectl exec -i -n awsome deploy/api -- python -c "import base64;exec(base64.b64decode('$b64').decode())"
if ($LASTEXITCODE) { throw '등록 실패' }

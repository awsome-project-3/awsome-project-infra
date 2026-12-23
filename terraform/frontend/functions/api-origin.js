// /api/* 요청에 비밀 헤더 추가: 우리 CloudFront를 거친 요청임을 백엔드에 증명 (D-014)
// 값은 KeyValueStore에서 읽음. 읽지 못하면 요청이 백엔드로 전달되지 않음
import cf from 'cloudfront';

const store = cf.kvs();

async function handler(event) {
  const request = event.request;
  // 사용자가 같은 이름의 헤더를 보내도 항상 덮어씀
  request.headers['x-origin-verify'] = { value: await store.get('origin-verify') };
  return request;
}

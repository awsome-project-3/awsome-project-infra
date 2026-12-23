// SPA 라우팅: 파일이 아닌 주소(/courses/1 등)는 index.html로 전달
// 브라우저 주소는 그대로 유지되고 화면 전환은 React Router가 처리
function handler(event) {
  var request = event.request;
  var lastSegment = request.uri.split('/').pop();

  // 확장자가 있으면 실제 파일 요청 (app.js, model.onnx 등)
  if (!lastSegment.includes('.')) {
    request.uri = '/index.html';
  }

  return request;
}

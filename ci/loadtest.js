import http from 'k6/http';
import { check } from 'k6';
export const options = { vus: 10, duration: '60s', thresholds: { http_req_duration: ['p(95)<250'] } };
export default function () {
  const r = http.post(`${__ENV.TARGET}/predict`, open('../tests/golden.json'), { headers: { 'Content-Type': 'application/json' } });
  check(r, { 'status 200': (x) => x.status === 200 });
}

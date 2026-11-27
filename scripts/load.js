import http from 'k6/http';
import { check } from 'k6';
export const options = { stages: [{duration:'30s',target:10},{duration:'60s',target:30},{duration:'20s',target:0}], thresholds:{http_req_failed:['rate<0.01'],http_req_duration:['p(95)<500']} };
export default function(){ const r=http.get(__ENV.BASE_URL || 'http://localhost:8080/api/health'); check(r,{'status 200':x=>x.status===200}); }

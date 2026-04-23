/**
 * k6 Load Test — HPA Scale-Up Demo
 *
 * Stages:
 *   1. Warm up (2 min): 5 users  → baseline
 *   2. Ramp up (3 min): 5→50 users → triggers HPA scale-up
 *   3. Peak    (5 min): 50 users → watch pods multiply
 *   4. Ramp down(3 min): 50→5 users → HPA stabilization window
 *   5. Cool down(2 min): 5 users → watch pods scale down
 *
 * Usage:
 *   k6 run load-testing/k6/hpa-load-test.js -e APP_URL=http://<your-app-url>
 */

import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate, Trend, Counter } from 'k6/metrics';

// Custom metrics
const errorRate    = new Rate('error_rate');
const cpuBurnTrend = new Trend('cpu_burn_duration');
const requestsDone = new Counter('requests_completed');

// Load test config
export const options = {
    stages: [
        { duration: '2m', target: 5  },  // Warm up
        { duration: '3m', target: 50 },  // Ramp up — triggers HPA
        { duration: '5m', target: 50 },  // Peak load — watch pods scale
        { duration: '3m', target: 5  },  // Ramp down
        { duration: '2m', target: 5  },  // Cool down — watch pods scale down
    ],
    thresholds: {
        'http_req_duration': ['p(95)<2000'],  // 95% of requests under 2s
        'error_rate':        ['rate<0.05'],   // Error rate under 5%
    },
};

const APP_URL = __ENV.APP_URL || 'http://localhost:80';

export default function () {
    const scenario = Math.random();

    if (scenario < 0.5) {
        // 50% — CPU burn requests (triggers HPA scale-up)
        const res = http.get(`${APP_URL}/cpu-burn?duration=1&intensity=80`, {
            tags: { endpoint: 'cpu-burn' }
        });

        const ok = check(res, {
            'cpu-burn status 200': (r) => r.status === 200,
            'cpu-burn response has pod': (r) => r.json('pod') !== undefined,
        });

        errorRate.add(!ok);
        cpuBurnTrend.add(res.timings.duration);
        requestsDone.add(1);

    } else if (scenario < 0.8) {
        // 30% — stress endpoint
        const res = http.get(`${APP_URL}/stress?requests_count=50`, {
            tags: { endpoint: 'stress' }
        });

        check(res, { 'stress status 200': (r) => r.status === 200 });
        errorRate.add(res.status !== 200);
        requestsDone.add(1);

    } else {
        // 20% — health checks (simulate real traffic mix)
        const res = http.get(`${APP_URL}/health`, {
            tags: { endpoint: 'health' }
        });

        check(res, { 'health status 200': (r) => r.status === 200 });
        requestsDone.add(1);
    }

    sleep(Math.random() * 0.5); // Random sleep 0-500ms between requests
}

export function handleSummary(data) {
    console.log('\n=== Load Test Summary ===');
    console.log(`Total Requests:   ${data.metrics.requests_completed?.values?.count || 0}`);
    console.log(`Error Rate:       ${(data.metrics.error_rate?.values?.rate * 100 || 0).toFixed(2)}%`);
    console.log(`P95 Duration:     ${(data.metrics.http_req_duration?.values?.['p(95)'] || 0).toFixed(0)}ms`);
    console.log(`Avg CPU Burn:     ${(data.metrics.cpu_burn_duration?.values?.avg || 0).toFixed(0)}ms`);
    console.log('========================\n');
    return {};
}

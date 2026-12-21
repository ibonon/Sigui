# Sigui Demo UI

Premium pitch UI (Next.js) for the Sigui mission control.

## Run

From `demo-ui/`:

```bash
npm install
npm run dev
```

Open: `http://localhost:3001`

The UI connects to a local Sigui backend by default:

- WebSocket: `NEXT_PUBLIC_WS_URL` (default `ws://127.0.0.1:8000/ws/live`; see `app/hooks/useWebSocket.ts`)
- REST API: `NEXT_PUBLIC_API_URL` (default `http://127.0.0.1:8000`)

The backend also exposes `GET /demo/live` (SSE stream in `modules/gateway.py`), which this UI does not consume. No hosted endpoint is verified.

You can override the local endpoints with:

```bash
set NEXT_PUBLIC_API_URL=http://localhost:8000
set NEXT_PUBLIC_WS_URL=ws://localhost:8000/ws/live
```


# Edge runtime with this repo's functions/ folder baked in.
# Add or change a function under functions/<name>/index.ts and push: Openship rebuilds this image.
FROM supabase/edge-runtime:v1.79.2

COPY functions/ /home/deno/functions/

CMD ["start", "--user-worker-request-idle-timeout", "150000", "--event-worker", "/home/deno/functions/main/events", "--main-service", "/home/deno/functions/main"]

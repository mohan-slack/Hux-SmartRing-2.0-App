-- Public, read-only bucket for on-device ML models (no user data).
-- Holds GNM's small face-point model (Apache 2.0) for Recovery check-ins:
--   models/glr_head_small_v4_0/model.tflite  (33,359,088 bytes,
--   sha256 3bc19356b095dd4973e9781c771eb0838787f7dc5c3e1544b56c7670d01cb174)
-- The app checks size and SHA-256 before use. Uploads: dashboard or
-- service role only (no insert/update policy for app users).
insert into storage.buckets (id, name, public, file_size_limit)
values ('models', 'models', true, 52428800)
on conflict (id) do nothing;

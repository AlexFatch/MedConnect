# MedConnect (backend core)

## Run
1. `printf "SECRET_KEY=%s\nWEBHOOK_SECRET=%s\n" $(openssl rand -hex 32) $(openssl rand -hex 32) > .env`
2. `docker compose up --build` (first start generates `backend/migrations/`; commit it)
3. `docker compose exec api python seed.py` (dev only)
4. `docker compose exec api python -m pytest -q`

API base: `http://localhost:5000/api/v1`

## Layout
    backend/  app/{__init__,ext,models,services,auth,api}.py  tests/  seed.py

## Planned mobile layout (not yet written)
    mobile/lib/
      core/{config,api_client,token_storage,router}.dart
      features/{auth,patient,doctor,pharmacy,driver,admin}/
BASE_URL will come from `--dart-define=BASE_URL=...`.

## Not built yet
Flutter app, consultations, prescriptions, deliveries/OTP, chat, order cancel/refund, revenue export.
# MedConnect

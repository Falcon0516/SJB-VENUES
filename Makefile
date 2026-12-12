ENV_FILE_ARG := $(if $(wildcard .env),--env-file .env,)
COMPOSE := docker compose $(ENV_FILE_ARG) -f infra/docker-compose.yml
API_PORT ?= 8000
MAILPIT_UI_PORT ?= 8025
MINIO_CONSOLE_PORT ?= 9001

.PHONY: build up down logs migrate seed-min seed test lint openapi api-client psql reset-db

build:
	$(COMPOSE) build

up:
	docker image inspect sjb-venue-hub-backend:latest >/dev/null 2>&1 || $(COMPOSE) build
	$(COMPOSE) up -d
	@echo "Waiting for API health..."
	@for i in 1 2 3 4 5 6 7 8 9 10 11 12; do \
		if curl -sf http://localhost:$(API_PORT)/healthz >/dev/null 2>&1; then \
			echo "SJB Venue Hub is healthy at http://localhost:$(API_PORT) (Mailpit: http://localhost:$(MAILPIT_UI_PORT), MinIO: http://localhost:$(MINIO_CONSOLE_PORT))"; \
			exit 0; \
		fi; \
		sleep 2; \
	done; \
	echo "API did not become healthy in time"; exit 1

down:
	$(COMPOSE) down

logs:
	$(COMPOSE) logs -f api worker

migrate:
	$(COMPOSE) exec -T api alembic upgrade head

seed-min:
	$(COMPOSE) exec -T api python -m app.core.seed

seed:
	$(COMPOSE) exec -T api sh -c 'if [ -f scripts/seed.py ]; then python scripts/seed.py; else python -m app.core.seed; fi'

test:
	$(COMPOSE) exec -T api pytest -v --cov=app --cov-report=term-missing

lint:
	$(COMPOSE) exec -T api ruff check app tests alembic
	$(COMPOSE) exec -T api mypy app

openapi:
	$(COMPOSE) exec -T api sh -c 'if [ -f scripts/export_openapi.py ]; then python scripts/export_openapi.py; else python -m app.core.openapi; fi'

api-client:
	@echo "Regenerating Dart API client once packages/api_client is configured"
	@if [ -f tools/generate_api_client.sh ]; then sh tools/generate_api_client.sh; fi

psql:
	$(COMPOSE) exec postgres psql -U $${POSTGRES_USER:-sjb} -d $${POSTGRES_DB:-sjb_venue_hub}

reset-db:
	$(COMPOSE) exec -T api alembic downgrade base
	$(COMPOSE) exec -T api alembic upgrade head
	$(COMPOSE) exec -T api python -m app.core.seed

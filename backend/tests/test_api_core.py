from datetime import date
from fastapi.testclient import TestClient

from app.main import app, Base, SessionLocal
from app.security import current_user
from sqlalchemy import create_engine
from sqlalchemy.pool import StaticPool
import pytest

@pytest.fixture(autouse=True)
def isolated_db():
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    original = SessionLocal.kw["bind"]
    SessionLocal.configure(bind=engine)
    Base.metadata.create_all(engine)
    app.dependency_overrides[current_user] = lambda: "test-user"
    yield
    app.dependency_overrides.clear()
    SessionLocal.configure(bind=original)
    engine.dispose()

client = TestClient(app)


def test_health():
    response = client.get('/health')
    assert response.status_code == 200
    assert response.json()['status'] == 'ok'


def test_entry_crud_and_soft_delete():
    created = client.post('/v1/entries', json={
        'kind': 'hydration',
        'data': {'amount_ml': 500},
        'record_date': date.today().isoformat(),
    })
    assert created.status_code == 201
    item = created.json()
    assert item['data']['amount_ml'] == 500
    assert item['version'] == 1

    record_id = item['id']
    updated = client.patch(f'/v1/entries/{record_id}', json={'data': {'amount_ml': 750}})
    assert updated.status_code == 200
    assert updated.json()['data']['amount_ml'] == 750
    assert updated.json()['version'] == 2

    listed = client.get('/v1/entries', params={'kind': 'hydration', 'target_date': date.today().isoformat()})
    assert len(listed.json()) == 1

    deleted = client.delete(f'/v1/entries/{record_id}')
    assert deleted.status_code == 200
    assert client.get(f'/v1/entries/{record_id}').status_code == 404


def test_dashboard_and_summary():
    client.post('/v1/entries', json={'kind': 'body', 'data': {'weight_kg': 72.5}, 'record_date': date.today().isoformat()})
    client.post('/v1/entries', json={'kind': 'sleep', 'data': {'duration_minutes': 450}, 'record_date': date.today().isoformat()})
    dashboard = client.get('/v1/dashboard', params={'target_date': date.today().isoformat()}).json()
    assert dashboard['counts']['body'] == 1
    assert dashboard['counts']['sleep'] == 1

    summary = client.get('/v1/analytics/summary', params={'days': 30}).json()
    assert summary['records'] >= 2
    assert summary['active_dates'] >= 1


def test_owner_isolation():
    item = client.post('/v1/entries', json={'kind': 'hydration'}).json()
    app.dependency_overrides[current_user] = lambda: "other-user"
    assert client.get('/v1/entries').json() == []
    assert client.get('/v1/entries/' + item['id']).status_code == 404
    assert client.patch('/v1/entries/' + item['id'], json={'data': {}}).status_code == 404
    assert client.delete('/v1/entries/' + item['id']).status_code == 404
    assert client.get('/v1/dashboard').json()['counts'] == {}
    assert client.get('/v1/analytics/summary').json()['records'] == 0

def test_requires_identity():
    app.dependency_overrides.clear()
    assert client.get('/v1/entries').status_code == 401
    assert client.get('/v1/dashboard').status_code == 401
    assert client.get('/v1/analytics/summary').status_code == 401
    assert client.post('/v1/ai/chat', json={'message': 'hello'}).status_code == 401

def test_premium_fails_closed(monkeypatch):
    monkeypatch.delenv("SUNYA_BETA_SUBJECTS", raising=False)
    assert client.post('/v1/ai/chat', json={'message': 'hello', 'provider': 'sunya'}).status_code == 403

"""Tests for the Socket.IO connect handshake (US-24, QA finding F-02).

In-memory sqlite and a stubbed facade, so no database or running server
is needed.
"""
import time
from types import SimpleNamespace

import jwt
import pytest
from flask_socketio import ConnectionRefusedError

import app.sockets as sockets
from app import create_app
from app.config import Config
from app.extensions import socketio
from app.sockets.registry import registry


class TestConfig(Config):
    TESTING = True
    SQLALCHEMY_DATABASE_URI = "sqlite:///:memory:"
    # sqlite3.connect() rejects the Postgres-only connect_timeout option.
    SQLALCHEMY_ENGINE_OPTIONS = {}


@pytest.fixture
def app():
    return create_app(TestConfig)


def _token(app, *, user_id="user-1", token_type="access", expires_in=900):
    now = int(time.time())
    return jwt.encode(
        {"sub": user_id, "type": token_type, "iat": now, "exp": now + expires_in},
        app.config["SECRET_KEY"],
        algorithm="HS256",
    )


def _stub_groups(monkeypatch, list_groups_for_user):
    facade = SimpleNamespace(groups=SimpleNamespace(list_groups_for_user=list_groups_for_user))
    monkeypatch.setattr(sockets, "get_facade", lambda: facade)


def _refusal(app, auth):
    with app.test_request_context():
        with pytest.raises(ConnectionRefusedError) as refused:
            sockets.handle_connect(auth)
    return refused.value.error_args["message"]


def test_refusal_says_why(app):
    assert _refusal(app, None) == "missing_token"
    assert _refusal(app, {}) == "missing_token"
    assert _refusal(app, {"token": _token(app, expires_in=-1)}) == "token_expired"
    assert _refusal(app, {"token": "not-a-jwt"}) == "invalid_token"
    assert _refusal(app, {"token": _token(app, token_type="refresh")}) == "invalid_token"


def test_expired_token_is_refused_then_a_fresh_one_joins_the_users_groups(app, monkeypatch):
    _stub_groups(monkeypatch, lambda user_id: [SimpleNamespace(group_id="g1")])

    expired = socketio.test_client(app, auth={"token": _token(app, expires_in=-1)})
    assert not expired.is_connected()

    fresh = socketio.test_client(app, auth={"token": _token(app)})
    assert fresh.is_connected()
    (sid,) = registry.sids_for_user("user-1")
    # Every Socket.IO client is also in a room named after its own sid.
    assert set(socketio.server.rooms(sid)) == {sid, "user:user-1", "group:g1"}

    fresh.disconnect()
    assert registry.sids_for_user("user-1") == set()


def test_failure_while_joining_rooms_refuses_instead_of_hanging(app, monkeypatch):
    def database_down(user_id):
        raise RuntimeError("database down")

    _stub_groups(monkeypatch, database_down)
    monkeypatch.setattr(sockets, "join_room", lambda *args, **kwargs: None)

    with app.test_request_context() as ctx:
        ctx.request.sid = "sid-1"
        with pytest.raises(ConnectionRefusedError) as refused:
            sockets.handle_connect({"token": _token(app, user_id="user-2")})

    assert refused.value.error_args["message"] == "server_error"
    assert registry.sids_for_user("user-2") == set()

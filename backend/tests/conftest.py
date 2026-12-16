import os
import tempfile
from pathlib import Path

# Must be set before importing app.config / app.main during tests.
_tmp_dir = tempfile.mkdtemp(prefix="todo_time_square_backend_tests_")
os.environ.setdefault("ENVIRONMENT", "test")
os.environ.setdefault("DATABASE_PATH", str(Path(_tmp_dir) / "test.db"))
os.environ.setdefault("CORS_ORIGINS", "http://localhost:8000,https://app.example.com")
os.environ.setdefault("JWT_SECRET_KEY", "test-only-secret-key-0123456789abcdef")

"""
Sigui — minimal GraphQL server.

Serves the live schema (SQLite-backed agents/transactions + real evaluation)
over FastAPI. Mounted by launch_all.py at http://localhost:8001/graphql.
"""

from __future__ import annotations

from contextlib import asynccontextmanager
from datetime import datetime, timezone

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from strawberry.fastapi import GraphQLRouter

from modules.memory import memory
from .schema import schema


@asynccontextmanager
async def _lifespan(app: FastAPI):
    if memory._db is None:
        await memory.initialize()
    try:
        yield
    finally:
        await memory.close()


def create_app() -> FastAPI:
    """Create the FastAPI application exposing /graphql and /health."""
    app = FastAPI(
        title="Sigui GraphQL API",
        description="GraphQL API over the MemoClaw SQLite memory and risk engine",
        version="3.1.0",
        lifespan=_lifespan,
    )
    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )
    app.include_router(GraphQLRouter(schema, graphiql=True), prefix="/graphql")

    @app.get("/health")
    async def health_check():
        return {
            "status": "healthy",
            "service": "sigui-graphql",
            "version": "3.1.0",
            "timestamp": datetime.now(timezone.utc).isoformat(),
        }

    return app

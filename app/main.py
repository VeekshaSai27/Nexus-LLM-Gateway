
from fastapi import FastAPI

from app.api.routes.chat import router as chat_router


app = FastAPI(
    title="Nexus LLM Gateway",
    description="An intelligent LLM infrastructure and routing gateway.",
    version="0.1.0"
)


# Health check endpoint
@app.get("/")
async def root():

    return {
        "message": "Nexus LLM Gateway is running",
        "status": "healthy"
    }


# Register the chat API
app.include_router(
    chat_router,
    prefix="/v1",
    tags=["Chat Completions"]
)

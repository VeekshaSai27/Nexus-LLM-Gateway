
from fastapi import APIRouter, HTTPException

from app.schemas.chat import (
    ChatCompletionRequest,
    ChatCompletionResponse
)

from app.services.chat_service import process_chat_request


router = APIRouter()


@router.post(
    "/chat/completions",
    response_model=ChatCompletionResponse
)
async def chat_completions(
    request: ChatCompletionRequest
):

    # Streaming will be implemented separately
    if request.stream:
        raise HTTPException(
            status_code=501,
            detail="Streaming is not implemented yet."
        )

    try:
        response = await process_chat_request(request)

        return response

    except Exception as error:
        raise HTTPException(
            status_code=500,
            detail="Internal gateway error"
        ) from error

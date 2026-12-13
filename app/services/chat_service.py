from uuid import uuid4
from datetime import datetime, timezone

from app.schemas.chat import (
    ChatCompletionRequest,
    ChatCompletionResponse,
    ChatCompletionResponseMessage,
    ChatCompletionChoice,
    ChatCompletionUsage
)

from app.providers.factory import get_provider


async def process_chat_request(
    request: ChatCompletionRequest
) -> ChatCompletionResponse:

    provider = get_provider("gemini")

    provider_response = await provider.generate(request)

    response = ChatCompletionResponse(
        id=f"chatcmpl-{uuid4().hex}",

        created=int(
            datetime.now(timezone.utc).timestamp()
        ),

        model=provider_response.model,

        choices=[
            ChatCompletionChoice(
                index=0,

                message=ChatCompletionResponseMessage(
                    content=provider_response.content
                ),

                finish_reason="stop"
            )
        ],

        usage=ChatCompletionUsage(
            prompt_tokens=provider_response.prompt_tokens,
            completion_tokens=provider_response.completion_tokens,
            total_tokens=provider_response.total_tokens
        )
    )

    return response
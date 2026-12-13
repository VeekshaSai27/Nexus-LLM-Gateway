
from app.schemas.chat import (
    ChatCompletionRequest,
    ChatCompletionResponse,
    ChatCompletionResponseMessage,
    ChatCompletionChoice,
    ChatCompletionUsage
)

from uuid import uuid4
from datetime import datetime, timezone


async def process_chat_request(
    request: ChatCompletionRequest
) -> ChatCompletionResponse:

    # Generate a unique request ID
    request_id = f"chatcmpl-{uuid4().hex}"

    # Get the latest user message
    user_message = next(
        (
            message.content
            for message in reversed(request.messages)
            if message.role == "user"
        ),
        None
    )

    if user_message is None:
        response_content = (
            "Nexus received the request, but no user message was provided."
        )
    else:
        response_content = (
            "Nexus Gateway is working in mock mode. "
            f"Your message was: {user_message}"
        )

    # Construct an OpenAI-compatible response
    response = ChatCompletionResponse(

        id=request_id,

        created=int(datetime.now(timezone.utc).timestamp()),

        model=request.model,

        choices=[
            ChatCompletionChoice(
                index=0,
                message=ChatCompletionResponseMessage(
                    content=response_content
                ),
                finish_reason="stop"
            )
        ],

        usage=ChatCompletionUsage(
            prompt_tokens=0,
            completion_tokens=0,
            total_tokens=0
        )
    )

    return response

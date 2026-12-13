from typing import Literal, Optional
from pydantic import BaseModel, Field

class ChatMessage(BaseModel):
    role: Literal["system", "developer", "user", "assistant"]
    content: str

class ChatCompletionRequest(BaseModel):
    model: str = "auto"
    messages: list[ChatMessage]=Field(min_length=1)
    temperature: Optional[float] = Field(default=0.7, ge=0.0, le=2.0)
    max_tokens: Optional[int] = Field(default=None, ge=0)
    stream: bool=False

class ChatCompletionResponseMessage(BaseModel):
    role: Literal["assistant"]="assistant"
    content: str

class ChatCompletionChoice(BaseModel):
    index: int=0
    message: ChatCompletionResponseMessage
    finish_reason: str="stop"

class ChatCompletionUsage(BaseModel):
    prompt_tokens: int = 0
    completion_tokens: int = 0
    total_tokens: int = 0

class ChatCompletionResponse(BaseModel):
    id: str
    object: Literal["chat.completion"] = "chat.completion"
    created: int
    model: str
    choices: list[ChatCompletionChoice]
    usage: ChatCompletionUsage

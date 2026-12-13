import os

from dotenv import load_dotenv
from google import genai
from google.genai import types

from app.providers.base import LLMProvider, ProviderResponse


load_dotenv()


class GeminiProvider(LLMProvider):

    def __init__(self):

        api_key = os.getenv("GEMINI_API_KEY")

        if not api_key:
            raise ValueError("GEMINI_API_KEY is not configured")

        self.model = os.getenv(
            "GEMINI_MODEL",
            "gemini-3.8-flash"
        )

        self.client = genai.Client(api_key=api_key)

    async def generate(self, request):

        system_instructions = []
        conversation = []

        for message in request.messages:

            if message.role in ["system", "developer"]:
                system_instructions.append(message.content)

            elif message.role == "user":
                conversation.append({
                    "role": "user",
                    "parts": [{"text": message.content}]
                })

            elif message.role == "assistant":
                conversation.append({
                    "role": "model",
                    "parts": [{"text": message.content}]
                })

        if not conversation:
            raise ValueError("At least one user or assistant message is required")

        config = types.GenerateContentConfig(
            temperature=request.temperature,
            max_output_tokens=request.max_tokens,
            system_instruction="\n".join(system_instructions) or None
        )

        response = await self.client.aio.models.generate_content(
            model=self.model,
            contents=conversation,
            config=config
        )

        usage = response.usage_metadata

        return ProviderResponse(
            content=response.text or "",
            model=self.model,
            prompt_tokens=(
                usage.prompt_token_count if usage else 0
            ),
            completion_tokens=(
                usage.candidates_token_count if usage else 0
            ),
            total_tokens=(
                usage.total_token_count if usage else 0
            )
        )
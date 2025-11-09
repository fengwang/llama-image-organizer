from openai import OpenAI
import os

def llm_call( system_prompt, user_prompt, image_url, model, api_key=None, base_url=None, max_tokens=131072, max_completion_tokens=65536):
    """
    Call an LLM model with the given prompts and image URL.

    Args:
        system_prompt (str): The system prompt to set the context.
        user_prompt (str): The user prompt containing the main query.
        image_url (str): base64-encoded image URL to be included in the prompt.
        model (str): The model to use for the LLM call.
        api_key (str): API key for authentication.
        base_url (str, optional): Base URL for the API endpoint. Defaults to None.

    Returns:
        str: The response from the LLM model.
    """
    if base_url is None:
        if os.environ.get("BASE_URL") is not None:
            base_url = os.environ.get("BASE_URL")
        else:
            base_url = "https://api.openai.com/v1"
    if api_key is None:
        if os.environ.get("API_KEY") is not None:
            api_key = os.environ.get("API_KEY")
        else:
            api_key = "ollama"

    if model is None:
        if os.environ.get("MODEL") is not None:
            model = os.environ.get("MODEL")
        else:
            model = "mistral-small3.1:24b-instruct-2503-q8_0"


    try:
        # Initialize OpenAI client
        client = OpenAI(api_key=api_key, base_url=base_url)

        # Prepare messages
        if image_url is not None and image_url.strip() != "":
            messages = [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": [{"type":"text", "text":user_prompt}, {"type":"image_url", "image_url": {"url": image_url}}]},
            ]
        else:
            messages = [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ]

        # Call the chat completion endpoint
        response = client.chat.completions.create(
            model=model,
            messages=messages,
            max_tokens=max_tokens,
            max_completion_tokens=max_completion_tokens,
            timeout=5000,
        )

        # Extract and return the response content
        return response.choices[0].message.content

    except Exception as e:
        print(f"Error during LLM call: {str(e)}")
        return None

if __name__ == "__main__":
    # Example usage
    #def llm_call( system_prompt, user_prompt, image_url, model, api_key=None, base_url=None):
    system_prompt = "You are a helpful assistant."
    user_prompt = "What is the capital of France?"
    image_url = None
    base_url = 'http://localhost:10027/v1'
    model="mistral-small3.1:24b-instruct-2503-q8_0"
    response = llm_call(system_prompt, user_prompt, image_url, model, api_key="your_api_key", base_url=base_url, max_tokens=2048, max_completion_tokens=1024)
    print("LLM Response:", response)

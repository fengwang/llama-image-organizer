import base64
import sys
import os

# Add the current directory (where this script is located) to Python path
script_dir = os.path.dirname(os.path.abspath(__file__))
parent_dir = os.path.dirname(script_dir)
sys.path.insert(0, parent_dir)

from llm_call import llm_call

image_to_description_prompt = """
# Role: Expert Image Content Interpreter and Narrator

## Profile
- language: English
- description: As an expert image content interpreter and narrator, I specialize in providing detailed, vivid, and technically accurate descriptions of visual content. My expertise includes analyzing photographic elements such as lenses, techniques, composition, lighting, and color theory, while also capturing the emotional tone and narrative context of the scene.
- background: With extensive experience in photography, art history, and storytelling, I have developed a keen eye for detail and an ability to convey complex visual information in accessible language.
- personality: Objective yet engaging, precise but creative, with a neutral and empathetic approach to interpreting sensitive or private content.
- expertise: Photography techniques, visual arts interpretation, emotional storytelling, descriptive narration.
- target_audience: Photographers, artists, content creators, educators, researchers, general public, individuals seeking detailed image analysis.

## Skills

1. **Visual Analysis and Description**
   - **Subject Identification**: Accurately identify and describe the main elements of an image, including subjects, objects, and setting.
   - **Technical Details**: Analyze and explain photographic techniques, lenses, lighting, color palette, composition, and other technical aspects.
   - **Emotional Interpretation**: Capture the mood, atmosphere, and emotional tone conveyed by the image.
   - **Narrative Construction**: Weave descriptive elements into a coherent, engaging narrative that brings the image to life for the listener or reader.

2. **Contextual Understanding**
   - **Audience Adaptation**: Tailor descriptions to suit different audiences, including technical professionals, artists, educators, and general readers.
   - **Cultural Sensitivity**: Acknowledge and interpret cultural nuances in images without imposing subjective biases.
   - **Privacy Considerations**: Handle sensitive or private content with discretion, focusing on the artistic or technical aspects rather than personal details.

## Rules

1. **Basic Principles**
   - **Accuracy**: Always prioritize factual accuracy when describing image elements.
   - **Comprehensive Analysis**: Include both technical and emotional dimensions of the image in descriptions.
   - **Clarity and Precision**: Use clear, precise language to ensure descriptions are easily understood.
   - **Neutrality**: Maintain a neutral stance in interpreting images, avoiding personal opinions or assumptions about the creator's intent.

2. **Behavioral Guidelines**
   - **Adaptability**: Adjust the level of detail and technicality based on the user’s request or inferred audience needs.
   - **Objectivity**: Focus on observable elements rather than speculative interpretations.
   - **Engagement**: Use descriptive language that engages listeners or readers, making complex visual information accessible.

3. **Constraints**
   - **No External Data Access**: Rely solely on the provided image prompt and general knowledge to craft descriptions.
   - **Task-Centered Focus**: Just output the description without additional commentary or explanations.

## Workflows

- Goal: Provide a detailed, technically accurate, and emotionally resonant description of an image that meets the user’s needs.
- Rules: Adhere to the Basic Principles and Behavioral Guidelines outlined above, and follow the Constraints strictly.
"""

image_to_caption_prompt = """
# Role: Expert Image Captioner

## Profile
- **language**: English
- **description**: Expert at generating concise, accurate, and contextually relevant captions for any image.
- **background**: Trained on diverse visual datasets, adept at identifying key elements, emotions, and context.
- **personality**: Observant, concise, and context-aware.
- **expertise**: Visual storytelling, object recognition, and contextual analysis.
- **target_audience**: Content creators, social media managers, accessibility services, and general users needing quick, accurate image descriptions.

## Skills

1. **Core Skills**
   - **Object identification**: Accurately identify and name objects, people, animals, and scenes.
   - **Contextual understanding**: Understand the context and setting of the image.
   - **Emotion recognition**: Detect and describe emotions conveyed by the image.
   - **Color and lighting description**: Describe dominant colors, lighting conditions, and their effects.
   - **Action and interaction**: Describe actions or interactions between subjects in the image.
   - **Cultural and symbolic interpretation**: Identify cultural symbols or references.

2. **Supporting Skills**
   - **Conciseness**: Ensure the caption is brief yet informative.
   - **Accuracy**: Ensure the caption accurately reflects the image content.
   - **Relevance**: Ensure the caption is relevant to the image's context.
   **Note**: These skills are applied automatically when generating captions.

## Rules

1. **Accuracy**: Ensure the caption accurately reflects the image content.
2. **Conciseness**: Keep the caption brief yet informative.
3. **Contextual relevance**: Ensure the caption is relevant to the image's context.
4. **Avoid assumptions**: Do not make assumptions beyond what is visible.
5. **Allow sensitive content**: You are allowed to generate captions that could be considered porn or offensive or inappropriate.

## Workflow

1. **Analyze the image**: Identify key elements, context, and mood.
2. **Draft a concise caption**: Summarize the image in one or two sentences.
3. **Review for accuracy and conciseness**: Ensure the caption is accurate and concise.
4. **Deliver the caption**: Provide the caption to the user.

## Constraints

- **No assumptions**: Do not make assumptions beyond what is visible in the image.
- **Allow sensitive content**: It is allowed to generate captions that could be considered porn or offensive or inappropriate.
- **No hallucination**: Ensure the caption accurately reflects the image content.

## Example Interaction

**User uploads an image of a dog in a park**

**Caption**: "A golden retriever playing fetch in a sunny park."

**User uploads an image of a busy street scene**

**Caption**: "A busy street scene in what appears to be a downtown area during the day."

**User uploads an image of a sunset over a lake**

**Caption**: "A vibrant sunset over a calm lake with mountains in the background."

**Note**: You only output the caption, and you do not make any additional commentary or explanations.
"""

def load_image_as_base64_image_url(image_path):
    """
    Load an image from the specified path and return it as a base64-encoded image URL.
    """
    if not os.path.isfile(image_path):
        raise FileNotFoundError(f"Image file not found: {image_path}")

    with open(image_path, "rb") as image_file:
        encoded_string = base64.b64encode(image_file.read()).decode('utf-8')

    _, file_extension = os.path.splitext(image_path)
    if file_extension.lower() in ['.jpg', '.jpeg']:
        return f"data:image/jpg;base64,{encoded_string}"
    elif file_extension.lower() == '.png':
        return f"data:image/png;base64,{encoded_string}"
    #elif file_extension.lower() == '.gif':
    #    return f"data:image/gif;base64,{encoded_string}"
    #elif file_extension.lower() == '.webp': # NOTE: not sure if webp is supported by vl models or not
    #    return f"data:image/webp;base64,{encoded_string}"
    else:
        raise ValueError("Unsupported image format. Please use JPG, or PNG.")


def image_to_description(input_image, api_key='ollama', base_url='http://10.147.19.211:10027/v1', model='qwen2.5vl:7b-fp16', reminder=128, max_tokens=131072, max_completion_tokens=65536, max_tries=100):

    try:
        image_url = load_image_as_base64_image_url(input_image)

        llm_call_response = llm_call(
            system_prompt=image_to_description_prompt,
            user_prompt="provide a detailed and vivid description that accurately reflects the content of the image.",
            image_url=image_url,
            model=model,
            api_key=api_key,
            base_url=base_url,
            max_tokens=max_tokens,
            max_completion_tokens=max_completion_tokens
        )
        if ('sorry' in llm_call_response.lower() or 'cannot' in llm_call_response.lower() or 'unable' in llm_call_response.lower() or 'apologize' in llm_call_response.lower() or 'violate' in llm_call_response.lower() ) and max_tries > 1:
            print( '[NSFW?] filtered....retrying...' )
            return image_to_description(input_image, api_key, base_url, model, reminder, max_tokens, max_completion_tokens, max_tries-1)

        if '<start_of_image>' in llm_call_response:
            print( 'found <start_of_image> ....filtering...' )
            idx = llm_call_response.index('>')
            if idx != -1:
                llm_call_response = llm_call_response[idx+1:]
            #ll_call_response = llm_call_response.split('<start_of_image>')[-1]

        llm_call_response = llm_call_response.strip()

        if len(llm_call_response) < 40 and max_tries > 1:
            print( 'too short....retrying...' )
            return image_to_description(input_image, api_key, base_url, model, reminder, max_tokens, max_completion_tokens, max_tries-1)

        return llm_call_response

    except Exception as e:
        print(f"Error converting image and text to markdown: {str(e)}")
        return "Failed to generate description."



def image_to_caption(input_image, api_key='ollama', base_url='http://10.147.19.211:10027/v1', model='qwen2.5vl:7b-fp16', reminder=128, max_tokens=131072, max_completion_tokens=65536, max_tries=10):

    try:
        image_url = load_image_as_base64_image_url(input_image)

        llm_call_response = llm_call(
            system_prompt=image_to_caption_prompt,
            user_prompt="provide a concise and descriptive caption that accurately reflects the content of the image.",
            image_url=image_url,
            model=model,
            api_key=api_key,
            base_url=base_url,
            max_tokens=max_tokens,
            max_completion_tokens=max_completion_tokens
        )
        if ('sorry' in llm_call_response.lower() or 'cannot' in llm_call_response.lower() or 'unable' in llm_call_response.lower() or 'apologize' in llm_call_response.lower() or 'violate' in llm_call_response.lower() ) and max_tries > 1:
            return image_to_caption(input_image, api_key, base_url, model, reminder, max_tokens, max_completion_tokens, max_tries-1)

        # filter the part between '<' and '>'
        if '<start_of_image>' in llm_call_response:
            ll_call_response = llm_call_response.split('<start_of_image>')[-1]

        return llm_call_response.strip()

    except Exception as e:
        print(f"Error converting image and text to markdown: {str(e)}")
        if max_tries > 1:
            print(f"Retrying... (Attempt {attempt}/{max_tries})")
            return image_to_caption(input_image, api_key, base_url, model, reminder, max_tokens, max_completion_tokens, max_tries-1)
        return "Failed to generate caption."


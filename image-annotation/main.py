import sys
import os
import glob
import json
import hashlib
import shutil

script_dir = os.path.dirname(os.path.abspath(__file__))
parent_dir = os.path.dirname(script_dir)
sys.path.insert(0, parent_dir)

from image_caption_and_description import image_to_description
from image_caption_and_description import image_to_caption


def get_image_paths_recursive(folder_path):
    image_extensions = {'.jpg', '.jpeg', '.png' }

    image_paths = []

    # Check if the folder exists
    if not os.path.isdir(folder_path):
        raise ValueError(f"The folder path '{folder_path}' does not exist or is not a directory.")

    # Walk through the directory tree
    for root, _, files in os.walk(folder_path):
        for file in files:
            if os.path.splitext(file)[1].lower() in image_extensions:
                image_paths.append(os.path.join(root, file))

    return image_paths



def calculate_md5(fname):
    hash_md5 = hashlib.md5()
    with open(fname, "rb") as f:
        for chunk in iter(lambda: f.read(4096), b""):
            hash_md5.update(chunk)
    ans = hash_md5.hexdigest()
    return str(ans)



def process_folder( base_url, api_key, model, input_folder_path='/input', output_folder_path='/output' ):
    # get all images in the input folder recursively
    images = get_image_paths_recursive( input_folder_path )
    print( f'Found {len(images)} images in {input_folder_path}' )

    for image in images:
        description = image_to_description(image, api_key=api_key, base_url=base_url, model=model)
        #description = description.replace( '"', '' )
        #description = description.replace( "'", "" )
        caption = image_to_caption(image, api_key=api_key, base_url=base_url, model=model)
        #caption = caption.replace( '"', '' )
        #caption = caption.replace( "'", "" )

        md5_hash = calculate_md5( image )

        # write caption and description to a json file
        json_file = os.path.join( output_folder_path, md5_hash + '.json' )
        payload = { 'caption': caption, 'description': description }
        with open(json_file, 'w', encoding='utf8') as f:
            json.dump(payload, f, indent=4, ensure_ascii=False)

        # move image to output folder
        _, file_extension = os.path.splitext( image )
        new_image_filename = os.path.join( output_folder_path,  md5_hash + file_extension )
        # copy image to output folder
        os.makedirs( output_folder_path, exist_ok=True )
        shutil.copy2( image, new_image_filename )
        #os.rename( image, new_image_filename )

        print( f'{image} -> {new_image_filename}, {json_file}' )


if __name__ == '__main__':

    if os.environ.get("BASE_URL") is not None:
        base_url = os.environ.get("BASE_URL")
    else:
        #base_url = "http://127.0.0.1:11434/v1"
        base_url = "http://127.0.0.1:10027/v1"

    if os.environ.get("API_KEY") is not None:
        api_key = os.environ.get("API_KEY")
    else:
        api_key = "ollama"

    if os.environ.get("MODEL") is not None:
        model = os.environ.get("MODEL")
    else:
        model = "qwen3-vl:8b-instruct-bf16"


    process_folder( base_url=base_url, api_key=api_key, model=model, input_folder_path='/input', output_folder_path='/output' )



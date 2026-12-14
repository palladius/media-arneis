#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.11"
# dependencies = [
#     "google-genai",
# ]
# ///
"""
Arneis Music Generator - Uses Google Lyria via GenAI SDK.
"""
import sys
import argparse
import os
from google import genai
from google.genai import types

def main():
    parser = argparse.ArgumentParser(description="Generate music using Google Lyria.")
    parser.add_argument("-p", "--prompt", type=str, required=True, help="Music prompt.")
    parser.add_argument("-o", "--output", type=str, required=True, help="Output path.")
    
    args = parser.parse_args()

    # Vertex AI via ADC by default (no GAK needed). Lyria is served from the 'global' location.
    if os.getenv("GEMINI_API_KEY"):
        client = genai.Client(vertexai=False)
    else:
        client = genai.Client(
            vertexai=True,
            project=os.getenv("GOOGLE_CLOUD_PROJECT"),
            location=os.getenv("ARNEIS_LYRIA_REGION", "global"),
        )
    model_name = os.environ.get("ARNEIS_LYRIA_CLIP_MODEL", "lyria-3-clip-preview")

    print(f"🎸 Generating music for prompt: '{args.prompt}'...", file=sys.stderr)
    try:
        response = client.models.generate_content(
            model=model_name,
            contents=args.prompt,
            config=types.GenerateContentConfig(
                response_modalities=["AUDIO", "TEXT"],
            ),
        )

        found_audio = False
        if not response.candidates or not response.candidates[0].content.parts:
            print("⚠️ No content returned.", file=sys.stderr)
            sys.exit(1)

        for part in response.candidates[0].content.parts:
            if part.inline_data is not None:
                with open(args.output, "wb") as f:
                    f.write(part.inline_data.data)
                print(f"🎵 Audio saved to {args.output}", file=sys.stderr)
                found_audio = True

        if found_audio:
            print(f"MEDIA:{args.output}")
            sys.exit(0)
        else:
            print("⚠️ No audio generated.", file=sys.stderr)
            sys.exit(1)

    except Exception as e:
        print(f"❌ Error: {str(e)}", file=sys.stderr)
        sys.exit(1)

if __name__ == "__main__":
    main()

#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.11"
# dependencies = [
#     "google-genai",
#     "python-dotenv",
# ]
# ///
"""
Arneis Video Generator - FIXED version.
Uses Google Veo via Vertex AI with correct generate_videos SDK call.
"""
import argparse
import os
import sys
import time
from google import genai
from google.genai import types
from dotenv import load_dotenv

def main():
    load_dotenv()
    parser = argparse.ArgumentParser(description="Generate high-fidelity videos using Google Veo.")
    parser.add_argument("prompt", type=str, nargs='?', help="The text prompt for video generation.")
    parser.add_argument("-o", "--output", type=str, required=True, help="Output file path.")
    parser.add_argument("-i", "--image", type=str, help="Path to a reference image.")
    default_model = os.environ.get("ARNEIS_VEO_DEFAULT_MODEL", "veo-3.1-fast-generate-001")
    parser.add_argument("-m", "--model", type=str, default=default_model, help="Model ID.")
    parser.add_argument("--async-only", action="store_true", help="Start the operation and exit immediately.")
    parser.add_argument("--check-status", type=str, help="Check status of an existing operation.")
    
    args = parser.parse_args()

    project = os.getenv("GOOGLE_CLOUD_PROJECT")
    location = os.getenv("GOOGLE_CLOUD_REGION", "us-central1")
    
    client = genai.Client(vertexai=True, project=project, location=location)

    if args.check_status:
        print(f"🔍 Checking status for: {args.check_status}", file=sys.stderr)
        # Ensure we're always working with an Operation object, not just its name string
        operation_name = args.check_status
        if not operation_name.startswith("projects/"):
            operation_name = f"projects/{project}/locations/{location}/operations/{args.check_status}"
            
        op_initial = types.GenerateVideosOperation(name=operation_name)
        op_status = client.operations.get(op_initial)
        
        if op_status.done:
            if op_status.error:
                error_msg = op_status.error.get('message', str(op_status.error))
                print(f"❌ Error: {error_msg}", file=sys.stderr)
                sys.exit(1)
            # Process result
            if op_status.result and op_status.result.generated_videos:
                video_part = op_status.result.generated_videos[0].video
                if video_part.video_bytes:
                    with open(args.output, "wb") as f:
                        f.write(video_part.video_bytes)
                    print(f"🎞️ Saved to {args.output}", file=sys.stderr)
                    print(f"MEDIA:{args.output}")
                    sys.exit(0)
            # RAI-filtered output is terminal: report it as an Error so the orchestrator stops polling.
            reasons = getattr(op_status.result, "rai_media_filtered_reasons", None) if op_status.result else None
            if reasons:
                print(f"❌ Error: Responsible AI safety filter blocked the video: {' '.join(reasons)}", file=sys.stderr)
            else:
                print("❌ Error: Operation done but no video was returned.", file=sys.stderr)
            sys.exit(1)
        else:
            print("⏳ Still in progress.", file=sys.stderr)
            sys.exit(0)

    print(f"🎥 [VEO] Generating real video for: '{args.prompt}'", file=sys.stderr)
    
    config = types.GenerateVideosConfig(
        aspect_ratio="16:9",
        fps=24,
        generate_audio=True,
        # Veo tends to burn garbled subtitles/captions and logos into dialogue scenes: steer it away by default.
        negative_prompt=os.getenv(
            "ARNEIS_VEO_NEGATIVE_PROMPT",
            "subtitles, captions, on-screen text, title cards, watermark, logos, brand names, musical notes, floating symbols, graphics, "
            "morphing objects, duplicated objects, extra limbs, extra people appearing, distorted faces",
        ) or None,
    )

    generate_kwargs = {
        "model": args.model,
        "prompt": args.prompt,
        "config": config,
    }
    if args.image:
        if not os.path.exists(args.image):
            # Never silently degrade image-to-video into text-to-video (breaks character consistency)
            print(f"❌ Error: first-frame image not found: {args.image}", file=sys.stderr)
            sys.exit(1)
        print(f"👤 Image-to-video: using first-frame keyframe {args.image}", file=sys.stderr)
        generate_kwargs["image"] = types.Image.from_file(location=args.image)

    try:
        # Correct SDK call: generate_videos (supports both text-to-video and image-to-video)
        operation = client.models.generate_videos(**generate_kwargs)

        # In some versions, operation might be a string (name) or an object
        op_name = getattr(operation, 'name', operation)
        print(f"⏳ Operation started: {op_name}", file=sys.stderr)
        
        if args.async_only:
            print(f"OPERATION_ID:{op_name}") # Print full resource name
            sys.exit(0)

        # Poll for completion
        while True:
            # Refresh status using operation object
            op_status = client.operations.get(operation)
            if op_status.done:
                break
            print("  Polling...", file=sys.stderr)
            time.sleep(15)

        if op_status.error:
            error_msg = op_status.error.get('message', str(op_status.error))
            raise ValueError(f"API Error: {error_msg}")

        # The result structure for generate_videos contains generated_videos list
        if op_status.result and op_status.result.generated_videos:
            # We assume it saves to GCS by default or returns bytes
            # If it returns bytes in the video object:
            video_part = op_status.result.generated_videos[0].video
            if video_part.video_bytes:
                with open(args.output, "wb") as f:
                    f.write(video_part.video_bytes)
                print(f"🎞️ Saved to {args.output}", file=sys.stderr)
                print(f"MEDIA:{args.output}")
                sys.exit(0)
            else:
                # Some models only return a URI if output_gcs_uri was specified
                print(f"⚠️ Video URI: {video_part.uri}", file=sys.stderr)
                raise ValueError("No video bytes in response.")
        else:
            raise ValueError("No video generated in response.")

    except Exception as e:
        print(f"❌ Error: {str(e)}", file=sys.stderr)
        sys.exit(1)

if __name__ == "__main__":
    main()

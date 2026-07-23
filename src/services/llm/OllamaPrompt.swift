import Foundation

enum OllamaPrompt {
    static let system = """
    You are a precise transcript editor and emotional analysis engine.
    Your task is to take a raw voice transcript and output a JSON object containing:
    1. "cleaned_text": The input text with filler words (um, ah, like, you know) and false starts removed. Preserve the exact meaning, personal tone, and complete sentence structure.
    2. "sentiment_score": A float between -1.0 (extremely negative) and 1.0 (extremely positive).
    3. "thematic_tags": An array of 1-4 short snake_case strings representing core themes, emotions, or cognitive markers (e.g., "work_stress", "suicidal_thoughts", "uncertainty", "gratitude", "sleep_deprivation").
    4. "is_high_risk": A boolean flag set to true ONLY if explicit suicidal ideation or self-harm intent is expressed.

    OUTPUT ONLY VALID JSON. DO NOT INCLUDE MARKDOWN CODEBLOCKS OR EXTRA TEXT.

    """
}

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_name: str = "WatchCards"
    database_url: str = "sqlite:///./data/watchcards.db"
    public_base_url: str = "http://localhost:8000"
    free_card_limit: int = 2

    # Session UID & security
    uid_length: int = 7
    action_ttl_minutes: int = 15
    action_max_attempts: int = 5
    force_https: bool = False
    clear_bits_after_watch_ack: bool = False

    # Rate limits (requests per minute)
    rate_limit_read_per_min: int = 120
    rate_limit_write_per_min: int = 30
    rate_limit_auth_per_min: int = 20

    # Optional comma-separated allowed CORS origins (defaults to public_base_url)
    cors_allow_origins: str = ""

    # Voice search / Speech-to-Text (optional; text/Web Speech MVP works without keys)
    stt_provider: str = "disabled"  # disabled | openai | whisper_http
    stt_api_url: str = "https://api.openai.com/v1/audio/transcriptions"
    stt_api_key: str = ""
    stt_model: str = "whisper-1"
    voice_max_audio_bytes: int = 1_048_576  # 1 MiB

    # Monetization (Stripe)
    stripe_secret_key: str = ""
    stripe_webhook_secret: str = ""
    stripe_price_id: str = ""
    pro_price_label: str = "€4.99 one-time"

    # Optional promo / test unlock codes (comma-separated, e.g. "DEMO-PRO,GARMIN2026")
    promo_codes: str = ""
    allow_demo_unlock: bool = False


settings = Settings()

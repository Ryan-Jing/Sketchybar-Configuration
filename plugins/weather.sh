#!/bin/bash
# ~/.config/sketchybar/plugins/weather.sh

NAME="${NAME:-weather}"  # Default to "weather" if not set by sketchybar

CACHE_FILE="/tmp/sketchybar_weather"
CACHE_AGE=1800
CURL=/usr/bin/curl
JQ=/opt/homebrew/bin/jq

# Use cache if fresh
if [[ -f "$CACHE_FILE" ]] && [[ $(($(date +%s) - $(stat -f%m "$CACHE_FILE"))) -lt $CACHE_AGE ]]; then
    source "$CACHE_FILE"
    sketchybar --set "$NAME" icon="$ICON" # label="$LABEL" #"${NAME}.label"
    exit 0
fi

# Try wttr.in first (auto IP location)
WEATHER=$($CURL -s --max-time 8 "https://wttr.in?format=j1" 2>/dev/null)

# Fallback to Open-Meteo + IP geolocation
if [[ -z "$WEATHER" ]] || ! echo "$WEATHER" | $JQ empty 2>/dev/null; then
    COORDS=$($CURL -s --max-time 5 "https://ipapi.co/latlong/")
    LAT=$(echo "$COORDS" | cut -d',' -f1)
    LON=$(echo "$COORDS" | cut -d',' -f2)

    if [[ -n "$LAT" ]]; then
        # Add is_day to the request
        WEATHER=$($CURL -s "https://api.open-meteo.com/v1/forecast?latitude=$LAT&longitude=$LON&current=temperature_2m,weather_code,is_day")
        CODE=$(echo "$WEATHER" | $JQ -r '.current.weather_code')
        IS_DAY=$(echo "$WEATHER" | $JQ -r '.current.is_day')
        TEMP=$(echo "$WEATHER" | $JQ -r '.current.temperature_2m | round')

        # WMO weather codes to icons
        case "$CODE" in
            0)
                if [[ "$IS_DAY" == "0" ]]; then
                    ICON="○"
                else
                    ICON="⏺"
                fi
                ;;
            1|2|3)
                ICON="∴" ;;
            45|48)
                ICON="☁" ;;
            51|53|55)
                ICON="☂" ;;
            61|63|65|80|81|82)
                ICON="☔" ;;
            71|73|75|77|85|86)
                ICON="❄" ;;
            95|96|99)
                ICON="⛈" ;;
            *)
                ICON="ᛃ" ;;
        esac
        LABEL="${TEMP}°C"
    else
        ICON="ᛃ"
        LABEL="--"
    fi
else
    CONDITION=$(echo "$WEATHER" | $JQ -r '.current_condition[0].weatherDesc[0].value')
    TEMP=$(echo "$WEATHER" | $JQ -r '.current_condition[0].temp_C')

    # Simple day/night check based on local time (6 AM to 7 PM is day)
    HOUR=$(date +%H)
    if (( HOUR >= 6 && HOUR < 19 )); then
        IS_DAY="1"
    else
        IS_DAY="0"
    fi

    case "$CONDITION" in
        "Thundery outbreaks possible"|"Patchy light rain with thunder"|"Moderate or heavy rain with thunder"|"Patchy light snow with thunder"|"Moderate or heavy snow with thunder")
            ICON="⛈" ;;
        "Patchy snow possible"|"Patchy sleet possible"|"Blowing snow"|"Blizzard"|"Light sleet"|"Moderate or heavy sleet"|"Patchy light snow"|"Light snow"|"Patchy moderate snow"|"Moderate snow"|"Patchy heavy snow"|"Heavy snow"|"Ice pellets"|"Light sleet showers"|"Moderate or heavy sleet showers"|"Light snow showers"|"Moderate or heavy snow showers"|"Light showers of ice pellets"|"Moderate or heavy showers of ice pellets")
            ICON="❄" ;;
        "Patchy rain possible"|"Patchy light rain"|"Light rain"|"Moderate rain at times"|"Moderate rain"|"Heavy rain at times"|"Heavy rain"|"Light freezing rain"|"Moderate or heavy freezing rain"|"Light rain shower"|"Moderate or heavy rain shower"|"Torrential rain shower")
            ICON="☔" ;;
        "Patchy freezing drizzle possible"|"Patchy light drizzle"|"Light drizzle"|"Freezing drizzle"|"Heavy freezing drizzle")
            ICON="☂" ;;
        "Mist"|"Fog"|"Freezing fog"|"Cloudy"|"Overcast")
            ICON="☁" ;;
        "Partly cloudy")
            ICON="∴" ;;
        "Sunny"|"Clear")
            if [[ "$IS_DAY" == "0" ]]; then
                ICON="○"
            else
                ICON="⏺"
            fi
            ;;
        *)
            ICON="ᛃ" ;;
    esac
    LABEL="${TEMP}°C"
fi

# Fallback icon if anything went wrong
ICON="${ICON:-ᛃ}"

echo "ICON='$ICON'" > "$CACHE_FILE"
echo "LABEL='$LABEL'" >> "$CACHE_FILE"
chmod 600 "$CACHE_FILE"

sketchybar --set "$NAME" icon="$ICON" # label="$LABEL" #"${NAME}.label"

#!/usr/bin/bash
# Makes a failed reading fail the whole pipeline, not just its first command
set -o pipefail

CONFIG_PATH=/data/options.json

METERS=$(jq --raw-output '.mbus_address // empty' $CONFIG_PATH)
PORT=$(jq --raw-output '.mbus_gateway_port // empty' $CONFIG_PATH)
DEVICE=$(jq --raw-output '.mbus_gateway // empty' $CONFIG_PATH)
MQTT_HOST=$(jq --raw-output '.mqtt_host // empty' $CONFIG_PATH)
MQTT_USER=$(jq --raw-output '.mqtt_user // empty' $CONFIG_PATH)
MQTT_PASS=$(jq --raw-output '.mqtt_pass // empty' $CONFIG_PATH)
MQTT_TOPIC=$(jq --raw-output '.mqtt_topic // empty' $CONFIG_PATH)

# Only send the login details that are set
MQTT_AUTH=()
[ -n "$MQTT_USER" ] && MQTT_AUTH+=(-u "$MQTT_USER")
[ -n "$MQTT_PASS" ] && MQTT_AUTH+=(-P "$MQTT_PASS")

METERARRAY=($(echo $METERS | tr ";" "\n"))

echo -e "\n $(date)"
echo "Sending data to host $MQTT_HOST as user '$MQTT_USER' using topic '$MQTT_TOPIC/'."

for METER in "${METERARRAY[@]}"
do
    echo -n "Getting data from $METER..."
    # The sed is for replacing the @ with _ to be able to match on it in HASS templates
    if ! METER_DATA=$(mbus-tcp-request-data-multi-reply "$DEVICE" "$PORT" "$METER" | xq . | sed -e "s/@/_/"); then
        echo "  ERROR: could not read the meter, nothing sent"
        continue
    fi
    if ! mosquitto_pub -h "$MQTT_HOST" "${MQTT_AUTH[@]}" \
        -t "$MQTT_TOPIC/$METER" -m "${METER_DATA}"; then
        echo "  ERROR: could not send the data to MQTT"
        continue
    fi
    BYTCNT=$(echo "$METER_DATA" | wc -c)
    echo "  $BYTCNT bytes sent"
done

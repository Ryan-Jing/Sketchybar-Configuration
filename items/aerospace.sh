echo "called with $1"
echo "$FOCUSED_WORKSPACE"

if [ "$1" = "$FOCUSED_WORKSPACE" ]; then
    sketchybar --set $NAME icon.color=0xddffffff
else
    sketchybar --set $NAME icon.color=0x80808080
fi

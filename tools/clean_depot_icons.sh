#!/bin/sh
# Makes the clean depots' and clean maintenance buildings' build menu icons
# (features clean_depot, clean_maintenance): the vanilla icon with a green
# leaf badge in its bottom right corner. The leaf is
# vanilla's "Ok" green (kellyGreen #4cbb17, the notification colour for
# achievements) on a light disc, so it reads on the dark build menu.
#   tools/clean_depot_icons.sh <game>/base/content <scratch dir>
# Needs ImageMagick 7 (magick) and unzip. Writes
# content/features/clean_depot/<kind>_depot_clean@2x.tga and
# content/features/clean_maintenance/<kind>_maint_station_clean@2x.tga,
# 240x150 32-bit uncompressed with a bottom-left origin, as the vanilla
# icons are.
set -eu
base=${1:?usage: $0 <game base/content dir> <scratch dir>}
work=${2:?usage: $0 <game base/content dir> <scratch dir>}
root=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$work"

GREEN='#4cbb17'
DARK='#2f7a0c'

badge() {
	# -flip with -orient BottomLeft: rows stored bottom first, as vanilla
	magick "$1" \
		\( -size 240x150 xc:none \
			-fill 'rgba(0,0,0,0.35)' -draw "circle 205,117 205,148" \
			-fill '#f6faf2' -stroke "$GREEN" -strokewidth 4 -draw "circle 204,114 204,142" \
			-stroke none -fill "$GREEN" \
			-draw "translate 204,114 path 'M -16,16 Q -18,-18 17,-17 Q 18,16 -16,16 Z'" \
			-stroke "$DARK" -strokewidth 2.5 -fill none \
			-draw "translate 204,114 path 'M -21,21 L -16,16 Q 0,0 12,-12'" \
		\) -compose over -composite -flip -orient BottomLeft -define tga:compression=none "$2"
}

# feature  output name  zip  path inside the zip
for spec in "clean_depot road_depot road road/road_depot/road_depot@2x.tga" \
	"clean_depot tram_depot road road/tram_depot/tram_depot@2x.tga" \
	"clean_depot rail_depot rail rail/rail_depot@2x.tga" \
	"clean_depot water_depot water water/water_depot@2x.tga" \
	"clean_maintenance road_maint_station road road/road_maint_station@2x.tga" \
	"clean_maintenance rail_maint_station rail rail/rail_maint_station@2x.tga" \
	"clean_maintenance water_maint_station water water/water_maint_station@2x.tga"; do
	set -- $spec
	out="$root/content/features/$1/$2_clean@2x.tga"
	unzip -oq "$base/depots/$3.zip" "$4" -d "$work" 2>/dev/null || test -f "$work/$4"
	badge "$work/$4" "$out"
	echo "$out"
done

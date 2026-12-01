#!/bin/zsh
# deliver.sh <master-4k.mp4> <out-dir> <repo-media-dir>
# Cuts everything the launch needs from the 4K master:
#   out-dir:   confetti-launch-4k.mp4 (copy), -1080p.mp4 (X Premium / general), -720p.mp4 (X default),
#              -github.mp4 (<10 MB, for a GitHub user-attachment), social-preview.jpg (1280×640 < 1 MB),
#              still-*.jpg (4K stills for posts, < 5 MB each)
#   media-dir: hero.webp (autoplaying README loop), pop.jpg, toast.jpg, question.jpg, displays.jpg
set -e
src=$1; out=$2; media=$3
mkdir -p $out $media
tmp=$(mktemp -d /tmp/confetti-deliver.XXXXXX)

cp $src $out/confetti-launch-4k.mp4
x264=(-c:v libx264 -preset slow -profile:v high -pix_fmt yuv420p -movflags +faststart -an)
# GitHub and X show the first frame as the thumbnail, and the film opens on black: the shared cuts
# start with one poster frame (the party pop at 4.95 s, frame 297), then the film from frame 0
poster() { echo "[0:v]trim=start_frame=297:end_frame=298,setpts=PTS-STARTPTS[p];[0:v]setpts=PTS-STARTPTS[m];[p][m]concat=n=2:v=1,scale=${1}:flags=lanczos" }
ffmpeg -v error -y -i $src -filter_complex "$(poster 1920:1080)" $x264 -crf 16 -maxrate 16M -bufsize 32M $out/confetti-launch-1080p.mp4
ffmpeg -v error -y -i $src -filter_complex "$(poster 1280:720)" $x264 -b:v 8M -maxrate 10M -bufsize 16M $out/confetti-launch-720p.mp4
# GitHub's free-plan attachment cap is 10 MB: two-pass at a bitrate that lands ~9.3 MB for 30 s
ffmpeg -v error -y -i $src -filter_complex "$(poster 1920:1080)" $x264 -b:v 2450k -pass 1 -passlogfile $tmp/p -f mp4 /dev/null
ffmpeg -v error -y -i $src -filter_complex "$(poster 1920:1080)" $x264 -b:v 2450k -pass 2 -passlogfile $tmp/p $out/confetti-launch-github.mp4

frame() { ffmpeg -v error -y -ss $1 -i $src -frames:v 1 $2; }
# README stills, 1600 px wide
for spec in "4.95 pop" "13.45 toast" "16.3 question" "18.45 jump" "23.6 displays"; do
  t=${spec% *}; name=${spec#* }
  frame $t $tmp/$name.png
  ffmpeg -v error -y -i $tmp/$name.png -vf "scale=1600:-1:flags=lanczos" -q:v 3 $media/$name.jpg
done
# Post stills at 4K, JPEG to stay under X's 5 MB
for spec in "1.15 1" "4.95 2" "6.7 3" "8.45 4" "13.45 5" "16.3 6" "20.6 7" "23.6 8" "28.6 9"; do
  t=${spec% *}; n=${spec#* }
  frame $t $tmp/s$n.png
  ffmpeg -v error -y -i $tmp/s$n.png -q:v 2 $out/still-$n.jpg
done
# Social preview: 2:1 from the end card
frame 28.6 $tmp/end.png
ffmpeg -v error -y -i $tmp/end.png -vf "crop=3840:1920:0:180,scale=1280:640:flags=lanczos" -q:v 3 $out/social-preview.jpg
# Hero loop: the three pop styles, 960 px, 30 fps
ffmpeg -v error -y -ss 3.95 -t 4.6 -i $src -vf "fps=30,scale=960:-1:flags=lanczos" $tmp/h%04d.png
img2webp -loop 0 -lossy -q 72 -m 6 -d 33 $tmp/h*.png -o $media/hero.webp >/dev/null
ls -la $out $media | awk '{print $5, $NF}'

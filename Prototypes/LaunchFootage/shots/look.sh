#!/bin/zsh
# Renders reel frames at the given times and tiles them 3-wide into out/<name>.png
#   ./look.sh <name> t1 t2 …     (times as the renderer names them: 8 not 8.0)
cd ${0:A:h}
name=$1; shift
times=(${@})
node kit/render.cjs frames ${(j:,:)times} >/dev/null || exit 1
inputs=() ; chains="" ; labels=""
i=0
for t in $times; do
  inputs+=(-i out/launch-${t}s.png)
  chains+="[$i:v]scale=480:-1[v$i];"
  labels+="[v$i]"
  i=$((i+1))
done
layout=$(python3 -c "print('|'.join(f'{(i%3)*480}_{(i//3)*270}' for i in range($i)))")
# ${i} with braces: zsh reads "$i:l…" as a modifier on $i
ffmpeg -v error -y $inputs -filter_complex "${chains}${labels}xstack=inputs=${i}:layout=${layout}" out/$name.png && echo out/$name.png

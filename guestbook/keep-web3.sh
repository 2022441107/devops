#!/bin/bash
cd "$(dirname "$0")" || exit 1
WANT=3
while true; do							# While로 계속 반복
  RUN=$(docker compose ps -q web | wc -l)			# ps로 현재 실행 중인 웹 지정
  if [ "$RUN" -lt "$WANT" ]; then
    echo "$(date '+%F %T') web=$RUN → $WANT 복구" >> keep.log
    docker compose up -d --scale web=$WANT
  fi
  sleep 10
done

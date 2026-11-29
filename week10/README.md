# 10주차

- Deployment가 ReplicaSet 생성 ReplicaSet이  Pod 관리

- 레이블 세 곳 일치 (이번 실습에서는 동일하게 설정)
  selector.matchLabels, template.labels, Service selector

- 서비스 = 대표번호
  Pod IP가 바뀌어도 상관없음 / 로드밸런싱 제공

- 멱등성
  apply는 몇 번을 해도 같음

- 롤링 업데이트
  새 ReplicaSet으로 하나씩 교체
  rollout undo = 이전 ReplicaSet 복원

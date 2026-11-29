# 11주차

- 이미지는 하나, 설정만 변경
  Build once, run anywhere
- ConfigMap = 설정 / Secret = 비밀
  [주의] Secret의 base64 인코딩 자체는 암호화가 아님
- 무상태
  앱이 유지해야 할 사용자 데이터를 Pod 내부에만 저장하지 않음
  공유 저장소를 사용하여 여러 Pod에서 일관된 서비스를 제공 가능
- resources requests/limits (cgroup)
  liveness("살아있니?" - 아니요: 재시작)
  readiness("준비됐니?" - 아니요: 트래픽 차단)
- 트러블슈팅
  readiness: READY 0/1, liveness: RESTARTS 상승, ConfigError: 이름 오타
  get → describe(Events) → logs

# 임태훈의 방명록 — DevOps 프로젝트

이름과 메시지를 남기는 Flask 방명록을 **코드 PR 하나로 검사 → 빌드 → 배포**까지 자동으로 흘려보내는 파이프라인입니다.
6주차부터 만든 방명록을 그대로 쓰고, 교안 11주차 53쪽의 설정들을 직접 바꿔 보며 결과를 확인했습니다.

- 저장소: https://github.com/2022441107/devops
- 이미지: `ghcr.io/2022441107/guestbook:<커밋 7자리>` (현재 배포: `5b6d900`)

![결과 화면](images/result2.png)

---

## 1. 아키텍처

```
코드 ──git push──▶ GitHub (저장소)
                     │ PR + Branch Protection (main-protect: PR 필수 + build 통과 필수)
                     ▼
        GitHub Actions ──검사(ruff)·테스트(unittest)·빌드──▶ ghcr.io/2022441107/guestbook:커밋해시
                                                              │ image 태그를 바꾸는 PR
                                                              ▼
┌────────────────────── Kubernetes (minikube) ──────────────────────┐
│  [Argo CD] ── Git(main, guestbook/k8s)과 계속 비교 · 자동 동기화     │
│                                                                    │
│  [Service: guestbook, NodePort 30081]                              │
│        │ selector: app=guestbook                                   │
│  [Deployment: guestbook, replicas 3] ── Pod ×3 ◀ ConfigMap, Secret │
│        │                                                           │
│  [Service: redis, ClusterIP] ── [Deployment: redis] ── Pod         │
└────────────────────────────────────────────────────────────────────┘
        ▲
사용자 ──브라우저 (minikube service guestbook)
```

![Argo CD](images/argocd.png)

## 2. 기술 스택

| 영역 | 사용 |
|---|---|
| 앱 | Python 3.12 / Flask 3.0, Redis 7 (redis-py 5.0) |
| 컨테이너 | Docker (python:3.12-slim, 일반 사용자 appuser로 실행) |
| CI | GitHub Actions — ruff(E9,F) → unittest → buildx(amd64, arm64) → GHCR |
| 레지스트리 | GitHub Container Registry (ghcr.io) |
| 오케스트레이션 | Kubernetes (minikube, docker driver) |
| CD | Argo CD (GitOps, automated + prune + selfHeal) |

## 3. 실행 방법

처음 받는 사람 기준입니다. (Docker Desktop, kubectl, minikube, gh 필요)

```bash
# 1. 클러스터 켜기
minikube start --driver=docker

# 2. 저장소 받기
gh repo clone 2022441107/devops
cd devops

# 3. 비밀값 만들기 (secret.yaml 은 Git에 올리지 않음)
cp guestbook/k8s/secret.yaml.example guestbook/k8s/secret.yaml
sed -i 's/CHANGE_ME/<원하는 비밀번호>/' guestbook/k8s/secret.yaml
kubectl apply -f guestbook/k8s/secret.yaml

# 4. 배포
kubectl apply -f guestbook/k8s
kubectl get pods                        # guestbook Pod 3개, redis Pod 1개 Running

# 5. 접속
minikube service guestbook
```

(선택) Argo CD로 운영하기 — 이후에는 Git만 바꾸면 클러스터가 따라옴:

```bash
kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts -f \
  https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl apply -f argocd-application.yaml
```

## 4. 배포 절차

```
1. 코드 수정 → 브랜치 → PR             → Actions: 검사 · 테스트 · 빌드 (PR에서는 푸시 안 함)
2. ✓ 확인 후 머지                       → Actions: ghcr.io/2022441107/guestbook:<커밋7자리> 게시
3. guestbook/k8s/deployment.yaml 의 image: 태그를 바꾸는 PR → 머지 (= 배포 승인)
4. Argo CD 가 Git 변경 감지 (약 3분)    → 롤링 업데이트 (readiness 통과한 Pod부터 트래픽)
5. 문제가 생기면 git revert PR          → Argo CD 가 이전 상태로 되돌림
```

실제로 한 예 (11/29): 제목 수정 PR [#24](https://github.com/2022441107/devops/pull/24) 머지 → 이미지 `5b6d900` 게시 → 태그 변경 PR [#25](https://github.com/2022441107/devops/pull/25) 머지 → Argo CD가 새 ReplicaSet으로 Pod 3개 교체. **배포에 kubectl 명령 0번.**

- 사람이 하는 일: 코드 작성, 리뷰, 머지, 결과 보고 판단
- 클러스터를 `kubectl` 로 직접 고치면 selfHeal 이 Git 상태로 되돌림 → 모든 변경은 Git PR로

![Actions](images/actions.png)

## 5. 설정

| 위치 | 키 | 값 | 설명 |
|---|---|---|---|
| ConfigMap `guestbook-config` | `APP_TITLE` | `임태훈의 방명록` | 화면 제목 |
| | `THEME_COLOR` | `#FFE7B5` | 테마 색 |
| | `REDIS_HOST` | `redis` | Redis Service 이름 |
| | `REDIS_PORT` | `6379` | |
| Secret `guestbook-secret` | `REDIS_PASSWORD` | (Git에 없음, `secret.yaml.example` 참고) | Redis 비밀번호 |
| Deployment | `replicas` | `3` | Pod 개수 |
| | `image` | `ghcr.io/2022441107/guestbook:5b6d900` | 배포할 이미지 |
| | resources | requests 64Mi/100m, limits 128Mi/500m | |
| | livenessProbe | `GET /healthz` 10초마다, 3번 실패 시 재시작 | |
| | readinessProbe | `GET /readyz` 5초마다 (Redis 안 되면 503 → 트래픽 제외) | |
| Service | `nodePort` | `30081` | 외부 접속 포트 |

> Secret 은 base64 **인코딩**일 뿐 암호화가 아니므로 Git에 올리지 않습니다.
> ConfigMap 을 바꾸면 `kubectl rollout restart deployment guestbook` 으로 Pod를 다시 띄워야 반영됩니다 (환경 변수는 Pod가 시작할 때 읽음).

## 6. 설정 바꿔 보기 (교안 11주차 53쪽)

모두 Git PR로 바꿨고, 머지 후 약 3분 안에 Argo CD가 클러스터에 반영했습니다.

| 바꾼 것 | PR | 결과 |
|---|---|---|
| `APP_TITLE`을 내 이름으로, `THEME_COLOR` 변경 | [#19](https://github.com/2022441107/devops/pull/19) | ConfigMap 반영 → `rollout restart` 후 화면 제목·색 변경. 이미지·코드는 그대로 |
| `replicas` 2 → 3 | [#20](https://github.com/2022441107/devops/pull/20) | Pod 1개 추가 (같은 ReplicaSet에서 개수만 늘어남) |
| (실험) `kubectl scale --replicas=10` | — | 1초 만에 Terminating → 다시 3개. Git에 없는 변경은 selfHeal 이 되돌림 |
| `nodePort` 30080 → 30081 | [#21](https://github.com/2022441107/devops/pull/21) | `kubectl get svc` 에 `80:30081/TCP`, `minikube service` 를 다시 실행해 접속 |
| liveness 경로를 일부러 `/devops`로 → 원복 | [#22](https://github.com/2022441107/devops/pull/22), [#23](https://github.com/2022441107/devops/pull/23) | 7-1 참고 |
| 코드 수정 → 새 이미지 → 배포 | [#24](https://github.com/2022441107/devops/pull/24), [#25](https://github.com/2022441107/devops/pull/25) | 새 태그 `5b6d900`, 제목 옆에 "· DevOps 프로젝트" |

![Pod 3개](images/pods.png)

## 7. 트러블슈팅 기록

### 7-1. probe 경로를 일부러 틀리게 (11/29 실험)

| 단계 | 내용 |
|---|---|
| 증상 | 사이트는 열리는데 guestbook Pod의 RESTARTS가 30~40초마다 1씩 증가 (재시작 직후 잠깐 READY 0/1) |
| 확인 | `kubectl get pods -w`, `kubectl get events --sort-by=.lastTimestamp \| grep -i liveness` → `Liveness probe failed: HTTP probe failed with statuscode: 404`, `Container web failed liveness probe, will be restarted` |
| 원인 | livenessProbe 경로를 `/healthz` → `/devops`(없는 주소)로 바꿈. 404가 3번 나오면 kubelet이 컨테이너를 재시작. readiness(`/readyz`)는 정상이라 트래픽은 계속 받음 |
| 조치 | `git revert` PR(#23) → Argo CD가 반영 |
| 결과 | RESTARTS 0 유지, Health 정상. 오타 전과 설정이 똑같아져서 Kubernetes가 예전 ReplicaSet(`5fd65c6dd6`)을 **다시 사용** |
| 배운 점 | CI(린트·테스트)는 **매니페스트 오타는 못 잡는다** / liveness 실패 = 재시작, readiness 실패 = 트래픽 제외 / 되돌릴 때도 Git으로 |

![probe 실패](images/fail-probe-1.png)

### 7-2. 설정만 바꿨는데 이미지가 매번 새로 빌드됨 (11/29 발견)

| 단계 | 내용 |
|---|---|
| 증상 | 배포 PR(#25)을 머지했더니 GHCR의 `latest`가 배포한 `5b6d900`이 아니라 `709ec5a` |
| 확인 | GitHub Actions 목록 — 설정 PR(#19~#23, #25)을 머지할 때마다 main 빌드가 돌아 새 태그(`a0133d6`, `709ec5a` 등)가 생김 |
| 원인 | 워크플로가 `guestbook/**` 변경 시 빌드하는데, k8s 설정 파일도 `guestbook/k8s/` 안에 있음 → 코드는 그대로여도 이미지가 다시 빌드됨 |
| 조치 | 배포에는 영향 없음 (deployment.yaml 은 `5b6d900`을 가리킴). 개선안: `paths-ignore: guestbook/k8s/**` 추가 또는 설정 폴더를 앱 폴더 밖으로 |
| 배운 점 | 트리거 경로를 정할 때 "무엇이 바뀌면 빌드가 필요한가"를 따져야 함 |

### 7-3. CI 첫 실행이 아예 안 돎 (11/16)

| 단계 | 내용 |
|---|---|
| 증상 | `CI 파이프라인 추가` 푸시 직후 Actions가 실패, 잡(job)이 하나도 실행되지 않음 |
| 확인 | Actions 탭에서 실행 이름이 워크플로 이름이 아니라 `.github/workflows/build.yml`로 표시, `gh run view --log-failed` → `log not found` |
| 원인 | `build.yml`에서 `defaults:`와 `steps:`를 `build:` 아래 4칸이 아니라 2칸으로 들여써서, 잡 밖의 잘못된 키가 됨 |
| 조치 | 들여쓰기 수정 커밋 (`워크플로 들여쓰기 수정`) |
| 결과 | 초록 ✓, 이후 PR마다 검사가 돌고 main 보호 규칙의 필수 검사로 등록 |

### 7-4. CI가 머지 전에 막아 준 것 (11/16, 일부러 넣은 오류)

| 넣은 오류 | 잡은 단계 | 로그 |
|---|---|---|
| `def broken(:` | 코드 검사 | `invalid-syntax: Expected a parameter or the end of the parameter list` |
| `print(APP_TITL)` | 코드 검사 | `F821 Undefined name APP_TITL` (compileall 은 통과) |
| `/healthz` 가 500 | 앱 동작 테스트 | `AssertionError: 500 != 200` |

---

## 느낀 점

- 다시 한다면 먼저 할 것: 계획을 구체적으로 잡아 모니터링까지 확인해 보고 싶습니다
- Docker: 이미지 하나로 여러 버전과 설정을 바꿔가면서 실행하기 쉬웠습니다
- Kubernetes: Pod가 죽거나 probe에 실패해도 알아서 다시 띄워 개수를 유지해 줘서 실험하기 편했습니다
- GitHub Actions: 코드 체크와 린트를 통해 잘못된 값을 잘 찾아 머지 전에 막을 수 있지만 린트로도 부족한 Probe 오타는 그대로 머지되는 걸 보며 보완이 필요하다고 생각했습니다
- Argo CD: 구체적인 구조를 눈으로 쉽게 파악할 수 있었고 Git 내용과 다른 점은 바로 원복되는 것을 보며 안정성이 높아졌습니다

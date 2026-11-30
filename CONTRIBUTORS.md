# Контрибьюторы

Спасибо всем, кто улучшает Джарвиса!

| Кто | Роль |
|-----|------|
| **CinTizer** | Создатель, мейнтейнер, тестирование, Rostelecom/роутер, токены и доступы |
| **J.A.R.V.I.S.** | Агент-разработчик, код, документация, релизы (`Jarvis <jarvis@localhost>`, SSH `jarvisos-build`) |

## Как добавить контрибьютора

Локально:
```bash
git config user.name "Имя"
git config user.email "you@example.com"
```
или один коммит:
```bash
git commit --author="Имя <you@example.com>" -m "…"
```

Добавить в список выше + открыть PR.

**Коллаборатор на GitHub** (добавить к репозиторию `CinTizer/jarvis`) — только админом репозитория
в веб-интерфейсе `Settings → Collaborators`, или через `gh`/`GITHUB_TOKEN`:
```bash
gh repo edit CinTizer/jarvis --add-collaborator <github-username>
# или API:
# PUT https://api.github.com/repos/CinTizer/jarvis/collaborators/<github-username>
```
SSH-ключ `jarvisos-build` **добавляет право push**, но **не создаёт коллаборатора**; для этого нужен GitHub API-токен/админка.

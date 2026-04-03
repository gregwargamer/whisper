# whisper mlx (macos)

application locale pour transcrire des fichiers audio ou video avec les modeles whisper openai via [mlx-whisper](https://github.com/ml-explore/mlx-examples/tree/main/whisper) sur puce apple silicon.

## prerequis

- macos sur **apple silicon** (mlx ne cible pas intel)
- [homebrew](https://brew.sh/) pour installer **ffmpeg** (obligatoire pour la conversion en wav 16 khz mono)

```bash
brew install ffmpeg
```

- python 3.11+ recommande (teste avec 3.13)

## execution en mode developpeur

depuis la racine du depot :

```bash
pip install -r requirements.txt
python -m app.main
```

premier lancement d un modele : telechargement depuis hugging face (cache standard `~/.cache/huggingface`).

## construction du bundle .app

```bash
pip install -r requirements.txt
pyinstaller pyinstaller.spec --noconfirm
```

sortie : `dist/WhisperMLX.app` (taille typique ~400 mo sur arm64, sans `torch` dans le bundle — voir `excludes` dans `pyinstaller.spec`)

l executable dans le bundle utilise le **ffmpeg du PATH** comme en developpement. si tu veux une machine sans brew, copie un binaire `ffmpeg` statique et adapte `app/core/media.py` pour le chercher a cote de l app.

## formats supportes en entree

extensions courantes : mp3, wav, m4a, aac, flac, ogg, opus, mp4, mov, mkv, webm, avi, m4v (liste dans `app/core/media.py`).

## sorties

- texte affiche dans l interface
- export `.txt`, `.srt`, `.vtt`

## depannage

- **ffmpeg introuvable** : `brew install ffmpeg` ou verifie `which ffmpeg`
- **premier run long** : telechargement du modele mlx depuis le hub
- **pyinstaller** : le bundle est volumineux (mlx + qt) ; build depuis le meme os et la meme arch (arm64) que la cible

## licence

depend des bibliotheques (pyqt/mits, mlx, whisper, etc.). verifie les licences des wheels installees.

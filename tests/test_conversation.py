"""Test de bout en bout d'Unmute en français, lancé DANS le conteneur backend par tester.sh.

1. Le TTS fabrique un échantillon de chaque voix de voices.yaml et deux questions orales (fichiers dans /tmp/test-fr).
2. Le client de test d'Unmute (unmute/loadtest) joue ces questions au backend comme un micro :
   STT -> Qwen4 -> TTS, et affiche transcriptions, réponses et latences.
"""
import asyncio
import subprocess
import sys
from pathlib import Path

import numpy as np
import sphn

import unmute.loadtest.loadtest_client as client
from unmute.llm.system_prompt import ConstantInstructions
from unmute.tts.text_to_speech import TextToSpeech, TTSAudioMessage, TTSClientEosMessage
from unmute.tts.voices import VoiceList

SORTIE = Path("/tmp/test-fr")
QUESTIONS = SORTIE / "questions"
PHRASE = "Bonjour, je suis l'une des voix françaises disponibles. Voici comment je parle au quotidien."
QUESTIONS_TEXTE = [
    "Bonjour ! Peux-tu me dire quelle est la capitale de l'Italie ?",
    "Combien font douze fois douze ?",
]


async def synthese(texte: str, voix: str) -> np.ndarray:
    tts = TextToSpeech(voice=voix)
    await tts.start_up()
    for mot in texte.split(" "):
        await tts.send(mot)
        await asyncio.sleep(0.05)
    await tts.send(TTSClientEosMessage())
    morceaux = [m.pcm for m in [m async for m in tts] if isinstance(m, TTSAudioMessage)]
    return np.concatenate(morceaux).astype(np.float32)


async def preparer():
    QUESTIONS.mkdir(parents=True, exist_ok=True)
    voix = [v for v in VoiceList().voices if v.good]
    for i, v in enumerate(voix, 1):
        audio = await synthese(PHRASE, v.source.path_on_server)
        sphn.write_wav(SORTIE / f"voix{i}.wav", audio, 24000)
        print(f"TTS OK : {v.name} ({v.source.path_on_server}) -> {len(audio) / 24000:.1f} s d'audio", flush=True)
    # Questions dites avec la 2e voix (l'assistant répond avec la 1re).
    for i, q in enumerate(QUESTIONS_TEXTE, 1):
        audio = await synthese(q, voix[1].source.path_on_server)
        wav = SORTIE / f"question{i}.wav"
        sphn.write_wav(wav, audio, 24000)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), str(QUESTIONS / f"question{i}.mp3")], check=True)
    print("Questions orales prêtes :", QUESTIONS_TEXTE, flush=True)


if __name__ == "__main__":
    asyncio.run(preparer())
    # Le client de test impose des consignes en anglais : on les remplace par les nôtres, en français.
    client.SmalltalkInstructions = lambda: ConstantInstructions(
        language="fr", text="Tu es un assistant vocal. Réponds en français, en une ou deux phrases courtes."
    )
    client.main(QUESTIONS, "ws://localhost:80", None, listen=False, n_workers=1, n_conversations=1)

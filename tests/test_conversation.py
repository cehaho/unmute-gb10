"""Test de bout en bout d'Unmute en français, lancé DANS le conteneur backend par tester.sh.

1. Le TTS fabrique un échantillon de chaque voix de voices.yaml et deux questions orales (fichiers dans /tmp/test-fr).
2. Ces questions sont jouées au backend comme un micro (émission reprise du client de test d'Unmute) :
   STT -> Qwen4 -> TTS. Le script affiche la conversation et vérifie transcriptions et réponses.
"""
import asyncio
import json
import subprocess
import sys
import time
from pathlib import Path

import numpy as np
import sphn
import websockets

import unmute.loadtest.loadtest_client as client
from unmute.llm.system_prompt import ConstantInstructions
from unmute.tts.text_to_speech import TextToSpeech, TTSAudioMessage, TTSClientEosMessage
from unmute.tts.voices import VoiceList

SORTIE = Path("/tmp/test-fr")
QUESTIONS = SORTIE / "questions"
PHRASE = "Bonjour, je suis l'une des voix françaises disponibles. Voici comment je parle au quotidien."
QUESTIONS_TEXTE = [
    "Quelle est la capitale de l'Italie ?",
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


async def conversation() -> bool:
    """Joue les questions au backend comme un micro et vérifie transcriptions et réponses."""
    questions = [sphn.read(QUESTIONS / f"question{i}.mp3", sample_rate=24000)[0][0] for i in range(1, len(QUESTIONS_TEXTE) + 1)]
    voix = client.get_voice("ws://localhost:80", None)
    historique: list[dict] = []
    t_question = None
    async with websockets.connect("ws://localhost:80/v1/realtime", subprotocols=[websockets.Subprotocol("realtime")]) as ws:
        a_emettre: asyncio.Queue = asyncio.Queue()
        emission = asyncio.create_task(client.emit_loop(ws, a_emettre, voix))
        restantes = list(questions)
        async for brut in ws:
            m = json.loads(brut)
            if m["type"] == "unmute.additional_outputs":
                historique = m["args"]["chat_history"]
            elif m["type"] == "response.audio.delta" and t_question is not None:
                print(f"  1er son de la réponse {time.time() - t_question:.1f} s après le début de la question", flush=True)
                t_question = None
            elif m["type"] == "response.audio.done":
                if not restantes:
                    break
                await asyncio.sleep(1.0)
                await a_emettre.put(restantes.pop(0))
                t_question = time.time()
            elif m["type"] == "error":
                print("ERREUR du backend :", m, flush=True)
                break
        await a_emettre.put(client.CloseStream())
        await emission
    print("\n--- Conversation ---")
    for msg in historique:
        if msg["role"] != "system":
            print(f"{msg['role']:>9} : {msg['content']}")
    texte_user = " ".join(m["content"] for m in historique if m["role"] == "user").lower()
    texte_bot = " ".join(m["content"] for m in historique if m["role"] == "assistant").lower()
    verifs = {
        "STT : « Italie » transcrit": "italie" in texte_user,
        "STT : « douze » transcrit": "douze" in texte_user or "12" in texte_user,
        "LLM : répond « Rome »": "rome" in texte_bot,
        "LLM : répond 144": "144" in texte_bot or "cent quarante" in texte_bot,
    }
    print("\n--- Vérifications ---")
    for nom, ok in verifs.items():
        print(("OK   " if ok else "ÉCHEC") + " " + nom)
    return all(verifs.values())


if __name__ == "__main__":
    asyncio.run(preparer())
    # Le client de test impose des consignes en anglais : on les remplace par les nôtres, en français.
    client.SmalltalkInstructions = lambda: ConstantInstructions(
        language="fr", text="Tu es un assistant vocal. Réponds en français, en une ou deux phrases courtes."
    )
    ok = asyncio.run(asyncio.wait_for(conversation(), timeout=180))
    print("\nRÉSULTAT :", "TEST RÉUSSI" if ok else "TEST EN ÉCHEC")
    sys.exit(0 if ok else 1)

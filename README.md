# Reimei

Application mobile **gratuite et open source** conçue pour rester utile quand le réseau mobile et Internet ne sont plus fiables (crise, catastrophe, conflit, etc.).

Reimei permet de communiquer, de s’entraider localement et de savoir si ses proches vont bien, **sans dépendre d’un serveur central** ni d’une connexion Internet permanente.

## Pourquoi ce projet ?

En situation de crise, les outils classiques (WhatsApp, Signal, etc.) deviennent rapidement inutilisables dès que les réseaux tombent.  
L’objectif de Reimei est d’offrir un outil simple, privé et local qui continue de fonctionner dans ces conditions, et de le laisser **gratuit et open source** pour que n’importe qui puisse l’utiliser, le vérifier et l’améliorer.

## Fonctionnalités visées (MVP)

1. **Messagerie chiffrée offline-first** — E2E, file locale, propagation mesh (Bluetooth) quand il n’y a plus de réseau.
2. **Ressources / mutualisation** — surplus et besoins visibles localement.
3. **Check-in cercle de confiance** — statut simple + localisation approximative, uniquement avec les personnes autorisées.

## Principes

- Gratuit et open source  
- Pas de compte obligatoire  
- Fonctionne au maximum en local / offline  
- Respect de la vie privée  
- Interface simple, sombre, utilisable en conditions dégradées  
- UI **française uniquement** pour le MVP (pas d’i18n multi-langue pour l’instant)  
- Android prioritaire  

## Architecture technique (offline-first)

```
lib/
  main.dart                 # Entrée + ProviderScope (Riverpod)
  app/                      # Thème M3 sombre, go_router, shell navigation
  core/
    crypto/                 # CryptoService (package cryptography)
    storage/                # Drift / SQLite (AppDatabase)
    mesh/                   # MeshTransport + StubMeshTransport
    models/                 # Modèles domaine communs
    providers.dart          # Providers Riverpod (DB, crypto, mesh, identité)
  features/
    home|messages|resources|checkin|settings/
```

### Couches

| Couche | Rôle |
|--------|------|
| **UI / features** | Écrans placeholder navigables, actions stub commentées |
| **State** | **Riverpod** (`flutter_riverpod`) — providers dans `core/providers.dart` |
| **Stockage** | **Drift** (SQLite) via `drift_flutter` — tables identité, conversations, messages (ciphertext), ressources, check-ins |
| **Crypto** | Package **`cryptography`** — X25519 + ChaCha20-Poly1305 (`CryptoService`) |
| **Mesh** | `BleMeshTransport` Android (un saut, Kotlin/GATT) ; `StubMeshTransport` sur Web/iOS/tests hôte |
| **Navigation** | **go_router** + `StatefulShellRoute` (5 onglets) |

### Offline-first

- Aucun backend et aucune auth obligatoire dans le MVP.  
- Toute donnée utile vit d’abord dans SQLite local.  
- Les messages sont conçus pour être stockés **chiffrés** ; le clair n’est qu’en mémoire UI.  
- Le transport mesh est interchangeable : brancher une implémentation Bluetooth sans toucher aux features.

### Points d’extension (commentés dans le code)

- **Identité locale** : génération de clés au 1er lancement + secure storage de la clé privée.  
- **Mesh réel** : `BleMeshTransport implements MeshTransport` (Android).  
- **Sync / outbox** : file de paquets + TTL / anti-boucle pour multi-hop.  
- **Double Ratchet / PFS** : durcir le protocole messagerie au-delà du X25519 statique.

## Stack & package

- Flutter / Dart  
- Application ID Android : `app.reimei.reimei` (org `app.reimei`)  
- Nom affiché : **Reimei**

### Dépendances clés

- `material_ui` (Material 3 — remplace `flutter/material` depuis Flutter 3.47+)  
- `flutter_riverpod` / `riverpod`  
- `go_router`  
- `drift` + `drift_flutter` + `path_provider` / `path`  
- `cryptography`  
- `uuid`, `intl`  
- Dev : `drift_dev`, `build_runner`, `flutter_lints`

## Démarrage

Prérequis : [Flutter](https://docs.flutter.dev/get-started/install) stable (testé avec **3.50.x** / Dart 3.14).

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter run   # device/émulateur Android recommandé
```

Régénérer le code Drift après modification de `lib/core/storage/database.dart` :

```bash
dart run build_runner build --delete-conflicting-outputs
```

### Web (Chrome)

Drift a besoin de `web/sqlite3.wasm` et `web/drift_worker.dart.js`
(déjà versionnés). `dart run drift_flutter build` n’existe pas dans
`drift_flutter` 0.2.x. Pour régénérer le worker :

```bash
dart compile js -O4 -o web/drift_worker.dart.js \
  --packages=.dart_tool/package_config.json \
  "$HOME/.pub-cache/hosted/pub.dev/drift-2.31.0/web/drift_worker.dart"
```

Puis :

```bash
flutter run -d chrome
```

## État actuel

L’identité locale est créée au premier lancement : la clé publique et l’empreinte sont dans Drift, la graine privée est dans le secure storage, et le nom se change dans Paramètres.
Les contacts sont locaux, ajoutés à la main et vérifiables par empreinte ; pas de QR.
Les messages chiffrés passent par la file locale persistante : Bluetooth LE Android à un saut, transport simulé sur Web/iOS ; sans relais, sans multi-hop.
Les messages reçus non lus sont comptés en direct dans l’accueil et la navigation ; ouvrir le fil les marque lus localement et retire son alerte. Android propose une seule fois la permission de notification au premier message reçu : seul le nom du contact est affiché, jamais le contenu. Aucun service permanent ni alerte garantie lorsque l’application est complètement fermée.

### Bluetooth Android — premier essai matériel à effectuer

Android 12+ est requis pour la découverte sans permission de localisation. Sur les versions antérieures, la radio signale cette limite et les messages restent en file. Les deux téléphones doivent déjà avoir la clé publique de l’autre. Dans Paramètres, **Activer le Bluetooth** demande les permissions de proximité puis relance la file ; le démarrage automatique n’ouvre aucun dialogue. Si la radio est désactivée, l’activer dans les réglages Android.

Le service et la caractéristique fixes sont définis uniquement dans `lib/core/mesh/ble_codec.dart`, puis transmis à Kotlin. `app.reimei/mesh` est le MethodChannel ; `app.reimei/mesh/events` est l’EventChannel séparé. Le MTU demandé est 512, avec fragmentation adaptée au MTU obtenu (23 par défaut). L’enveloppe versionnée ajoute la clé publique et l’UUID au ciphertext sur le câble seulement. Le framing et ses bornes sont documentés et testés dans le codec Dart.

Sans pair connecté, aucun essai n’est consommé. « Remis au réseau local » signifie que toutes les trames ont été acquittées par au moins une connexion GATT, pas que le contact a reçu ou lu le message. Une clé inconnue est ignorée sans contact automatique ; le compteur de Paramètres couvre la session courante. Un paquet reçu n’est jamais remis en file.

Le transport est lié à l’activité de l’application : garder les deux apps ouvertes au premier plan pour l’essai. Aucun service d’arrière-plan ni support BLE iOS n’est implémenté.

Validation matérielle à réaliser avec **deux Android 12+ compatibles publicité BLE** : échanger leurs clés publiques dans les contacts, activer le Bluetooth depuis Paramètres sur les deux appareils, attendre une connexion, envoyer « secret » depuis A, vérifier sur B une seule bulle lisible après réouverture et uniquement le blob chiffré dans SQLite. Répéter dans le sens B→A. Les tests sans téléphone ne prouvent pas ce parcours radio.

## Licence

Ce projet est sous licence [MIT](LICENSE) — libre d’utilisation, de modification et de redistribution.

## Inspiration

S’inspire notamment de solutions comme [bitchat](https://github.com/permissionlesstech/bitchat) pour la partie mesh Bluetooth.

# Clean Teeth (reescritura personal)

Temporizador de cepillado en SwiftUI (iOS 16.1+). Sin Mac: se compila en GitHub Actions.

## Compilar
1. Sube el repo a GitHub.
2. Actions > "Build IPA" > Run workflow (puedes poner tu Bundle ID).
3. Descarga el artefacto `CleanTeeth-ipa` (IPA sin firmar) y fírmalo con tu certificado.

El Bundle ID debe coincidir con el App ID de tu perfil de aprovisionamiento.

## Regenerar sonidos e icono
`python3 tools/make_assets.py` (requiere Pillow)

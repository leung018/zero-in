set -euo pipefail

# Exit if there are uncommitted changes (including untracked files)
if [[ -n "$(git status --porcelain)" ]]; then
  echo "❌ Working directory has uncommitted changes. Please commit or stash them before running this script."
  git status --porcelain
  exit 1
fi

# Default config
LOCAL_BUILD=false
SKIP_BRANCH_CHECK=false
PLATFORM=""
OUTPUT_FILE=""

# Parse arguments
for arg in "$@"; do
  case $arg in
    --local) 
      LOCAL_BUILD=true 
      ;;
    --skip-branch-check)
      SKIP_BRANCH_CHECK=true
      ;;
    --platform=*)
      PLATFORM="${arg#*=}"
      ;;
    *)
      echo "❌ Unknown argument: $arg"
      echo "Usage: $0 --platform=<android|ios> [--local] [--skip-branch-check]"
      exit 1
      ;;
  esac
done

# Only allow execution on main branch
CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD)
if [[ "$SKIP_BRANCH_CHECK" != true && "$CURRENT_BRANCH" != "main" ]]; then
  echo "❌ Script can only be run on the 'main' branch (current: $CURRENT_BRANCH). Use --skip-branch-check to bypass."
  exit 1
fi

# Validate platform argument
if [[ -z "$PLATFORM" ]]; then
  echo "❌ Platform is required"
  echo "Usage: $0 --platform=<android|ios> [--local] [--skip-branch-check]"
  exit 1
fi

if [[ "$PLATFORM" != "android" && "$PLATFORM" != "ios" ]]; then
  echo "❌ Invalid platform: $PLATFORM (must be 'android' or 'ios')"
  exit 1
fi

# Set output file based on platform
if [[ "$PLATFORM" == "android" ]]; then
  OUTPUT_FILE="zero-in.aab"
else
  OUTPUT_FILE="zero-in.ipa"
fi

if [ "$LOCAL_BUILD" = true ]; then
  # TODO: This if branch need to be tested.
  echo "🚧 Running local build with fixed output..."

  export EAS_BUILD_GIT_COMMIT_HASH="$(git rev-parse HEAD)"

  yarn install --immutable
  yarn cng:prod

  echo "🛠 Building $PLATFORM app..."
  eas build --platform "$PLATFORM" --profile production --local --output "$OUTPUT_FILE"

  echo "🚀 Submitting $PLATFORM local build to store..."
  eas submit --platform "$PLATFORM" --path "$OUTPUT_FILE"

  echo "✅ Local build & submit complete: $OUTPUT_FILE"
  echo "Remember to run yarn cng to restore the development environment after the build process."
else
  echo "☁️ Running cloud build with auto-submit..."

  echo "🛠 Building & submitting $PLATFORM app..."
  eas build --platform "$PLATFORM" --profile production --auto-submit

  echo "✅ Cloud build & submit complete"
fi
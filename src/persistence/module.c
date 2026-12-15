#include <errno.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

#include "../agifiles.h"
#include "../dependencyResolver.h"
#include "../helpers.h"
#include "../loadingScreen.h"
#include "../loadingScreen/render/vera.h"
#include "../logic.h"
#include "../object.h"
#include "../parser.h"
#include "../picture.h"
#include "../random.h"
#include "../sound.h"
#include "../timer.h"
#include "../view.h"
#include "../controllers.h"
#include "save/game.h"
#include "restore/game.h"
#include "format/layout.h"

/* Keep one cc65 translation unit in declaration and first-use order for bank placement. */
#include "restore/state.h"
#include "format/stream.h"
#include "restore/resources.h"
#include "restore/stateValidation.h"
#include "format/payload.h"
#include "format/files.h"
#include "restore/gameImpl.h"
#include "save/gameImpl.h"

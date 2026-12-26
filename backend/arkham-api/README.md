## Database Setup

After installing Postgres, run:

```
createuser arkham-horror-backend --password arkham-horror-backend --superuser
createdb arkham-horror-backend
createdb arkham-horror-backend_test
```

## Haskell Setup

1. If you haven't already, [install Stack](https://haskell-lang.org/get-started)
	* On POSIX systems, this is usually `curl -sSL https://get.haskellstack.org/ | sh`
2. Install the `yesod` command line tool: `stack install yesod-bin --install-ghc`
3. Build libraries: `stack build`

If you have trouble, refer to the [Yesod Quickstart guide](https://www.yesodweb.com/page/quickstart) for additional detail.

## Development

### Engine message limits

The following limits apply when adding card effects. The call sites below
cover authored game messages. Imported queues and manually constructed
messages can still contain unsupported combinations.

| Operation | Supported path and current callers |
| --- | --- |
| Remove found cards from the game | Reversed Lovers and upright Tower in `Arkham/Scenario.hs` target the investigator. `Investigator/Runner/Search.hs` handles `RemoveFoundFromGame`. The scenario deck runner does not. |
| Search zones | Both runners handle the deck, its top or bottom, and discard. Only investigator searches support hand, as used by The Raven Quill, Audience Participation and Fate of the Vale. Neither runner handles play, out of play or collection as search sources. |
| Even assignment | Eyes in the Walls sends `DamageEvenly` with horror only. The runner also supports damage alone. A single assignment with both positive amounts is unsupported. |
| Draw a specific card | `drawThisCardFromBy` handles player cards. Normal draws come from a player deck. Ikiaq and Your Other Half use `drawThisCardFrom` to redraw weaknesses. Encounter draws need the encounter draw flow. |
| Standalone setup | Create a game with a scenario ID and no campaign. The API treats campaign ID `00` as the same request. The scenario's `StandaloneSetup` supplies the bag. The saved campaign placeholder has no default tokens. |

### Development server

Start a development server with:

```
stack exec -- yesod devel
```

As your code changes, your site will be automatically recompiled and redeployed to localhost.

## Tests

```
stack test --flag arkham-horror-backend:library-only --flag arkham-horror-backend:dev
```

(Because `yesod devel` passes the `library-only` and `dev` flags, matching those flags means you don't need to recompile between tests and development, and it disables optimization to speed up your test compile times).

## Documentation

* [Custom chaos bags](docs/custom-chaos-bags.md): shared state, scenario-owned bags, save compatibility, and debugging.

* Read the [Yesod Book](https://www.yesodweb.com/book) online for free
* Check [Stackage](http://stackage.org/) for documentation on the packages in your LTS Haskell version, or [search it using Hoogle](https://www.stackage.org/lts/hoogle?q=). Tip: Your LTS version is in your `stack.yaml` file.
* For local documentation, use:
	* `stack haddock --open` to generate Haddock documentation for your dependencies, and open that documentation in a browser
	* `stack hoogle <function, module or type signature>` to generate a Hoogle database and search for your query
* The [Yesod cookbook](https://github.com/yesodweb/yesod-cookbook) has sample code for various needs

## Getting Help

* Ask questions on [Stack Overflow, using the Yesod or Haskell tags](https://stackoverflow.com/questions/tagged/yesod+haskell)
* Ask the [Yesod Google Group](https://groups.google.com/forum/#!forum/yesodweb)
* There are several chatrooms you can ask for help:
	* For IRC, try Freenode#yesod and Freenode#haskell
	* [Functional Programming Slack](https://fpchat-invite.herokuapp.com/), in the #haskell, #haskell-beginners, or #yesod channels.

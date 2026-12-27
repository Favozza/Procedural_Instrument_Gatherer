# Procedural Instrument Gatherer

Procedural musical instruments are among the more obscure and complex aspects of Dwarf Fortress. Each generated world features its own collection of instruments, with unique names, structures, materials, dimensions, and sound properties. Understanding and documenting these instruments can therefore be quite challenging, especially when trying to keep track of their characteristics across different civilizations and worlds.

I have encountered this difficulty for years, often resorting to manually compiling lists in my notebooks to document the instruments I discovered. This eventually led me to develop Procedural Instrument Gatherer, a DFHack script designed to automate the process.

The script extracts all procedural instruments from your loaded world in less than a second and generates a structured, searchable HTML report containing detailed information about each instrument, including:
- **Instrument name**, including its English translation to make it easier to remember!
- **Instrument subtype** (although not canonical, it provides a useful clue for imagining what the instrument might look like).
- **Complete structure**, including all components and the materials they must be made from.
- **Instrument size** and whether it must be placed like furniture (stationary instruments).
- **Sound properties**, for those who are more musically inclined.
- **Original description** provided by the game.

## Preview

Title with help and list of all the civilizations
![Procedural Instrument Gatherer preview](https://raw.githubusercontent.com/Favozza/Procedural_Instrument_Gatherer/refs/heads/main/Assets/header.png)

Example of instruments from different races
![Procedural Instrument Gatherer preview](https://raw.githubusercontent.com/Favozza/Procedural_Instrument_Gatherer/refs/heads/main/Assets/table.png)

With all this information neatly organized in one place, it has never been easier to build a music-themed fortress!


## Requirements
- *Dwarf Fortress* (v50.01 or later)
- [DFHack](https://github.com/DFHack/dfhack) installed

## Installation
1. Download the script from this repository.
2. Place the script file inside your `\dfhack-config\scripts\` folder.

## How to use it

1. Start Dwarf Fortress.
2. Load your world.
3. Open DFHack and run the script using the following command:

   ```text
   pro_ins_gat
   ```

4. That's it!

The script will automatically generate a file in your Dwarf Fortress folder named:

```text
pro_ins_gat_xxxx.html
```

Open it in your browser to explore all the procedural instruments found in your world!

## Feedback and Bug Reports
Procedural_Instrument_Gatherer is actively tested, but bugs may still exist.
If you find an issue, have a suggestion, or want to provide constructive feedback, please open an issue in this repository.

I'm not an expert in music, so if you spot any mistakes in the instrument descriptions, structures, or sound properties, please let me know.

## Open new branches
Contact me to start working on your own branch of this tool

## License
This project is licensed under the MIT License - see the LICENSE file for details.

## Third-Party Components & Data Notice:
* Dwarf Fortress Language Data: Created by Tarn and Zach Adams (Bay 12 Games). Used for translation and vocabulary mapping. All official rights to Dwarf Fortress content belong to Bay 12 Games.

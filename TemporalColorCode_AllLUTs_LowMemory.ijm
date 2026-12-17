// TemporalColorCode_AllLUTs_LowMemory.ijm
//
// Same result as TemporalColorCode_AllLUTs.ijm (max intensity projection, no
// scale bar, one PNG per LUT) for stacks too big to colour in memory.
//
// Instead of building a full RGB copy of the stack, it colours one slice at a
// time and keeps only a running maximum for each LUT. It asks at the start
// whether to reverse the slice order.
//
// For large data, open the stack with File > Import > TIFF Virtual Stack...
// (or Bio-Formats with "Use virtual stack"), keep its window ACTIVE, then run.

// How many LUTs are built during each read through the stack. Each one holds
// one RGB image (width x height x 4 bytes). Higher = fewer passes over the
// stack and faster, but more memory.
var lutsPerPass = 10;

macro "Temporal Color Code - All LUTs (Low Memory)" {
    if (nImages == 0) exit("No image is open.");
    srcID = getImageID();
    getDimensions(w, h, channels, slices, frames);
    if (channels > 1)
        exit("Cannot color-code multi-channel images!");
    if (slices > 1 && frames > 1)
        exit("Needs a stack with either Z slices or time frames, not both.");
    total = nSlices;
    if (total < 2) exit("Needs a stack with at least 2 slices.");
    depth = bitDepth();
    getMinAndMax(lo, hi);   // used to convert 16/32-bit slices to 8-bit

    reverse = getBoolean("Reverse the slice order?");
    suffix = "";
    if (reverse) suffix = "_reversed";
    outputDir = getDirectory("Choose a folder to save the PNGs");

    luts = makeLUTsArray();
    n = luts.length;

    setBatchMode(true);
    run("Select None");

    // Read every LUT's colour table once, up front.
    reds = newArray(n * 256);
    greens = newArray(n * 256);
    blues = newArray(n * 256);
    newImage("stamp", "8-bit black", 10, 10, 1);
    for (l = 0; l < n; l++) {
        run(luts[l]);
        getLut(r, g, b);
        for (k = 0; k < 256; k++) {
            reds[l * 256 + k] = r[k];
            greens[l * 256 + k] = g[k];
            blues[l * 256 + k] = b[k];
        }
    }
    close();

    nr = newArray(256);
    ng = newArray(256);
    nb = newArray(256);
    passes = -floor(-n / lutsPerPass);

    for (first = 0; first < n; first += lutsPerPass) {
        count = minOf(lutsPerPass, n - first);
        pass = floor(first / lutsPerPass) + 1;

        acc = newArray(count);
        for (m = 0; m < count; m++) {
            newImage("acc" + m, "RGB black", w, h, 1);
            acc[m] = getImageID();
        }

        for (i = 0; i < total; i++) {
            showStatus("Pass " + pass + "/" + passes + ", slice " + (i + 1) + "/" + total);
            showProgress((pass - 1 + i / total) / passes);

            if (reverse) z = total - i;
            else z = i + 1;

            selectImage(srcID);
            setSlice(z);
            run("Duplicate...", "title=frame");   // current slice only
            frameID = getImageID();
            if (depth != 8) {
                if (depth != 24) setMinAndMax(lo, hi);
                run("8-bit");
            }
            setMinAndMax(0, 255);

            color = floor((256 / total) * i);
            for (m = 0; m < count; m++) {
                c = (first + m) * 256 + color;
                for (j = 0; j < 256; j++) {
                    f = j / 255;
                    nr[j] = round(reds[c] * f);
                    ng[j] = round(greens[c] * f);
                    nb[j] = round(blues[c] * f);
                }
                selectImage(frameID);
                run("Duplicate...", "title=tint");
                tintID = getImageID();
                setLut(nr, ng, nb);
                run("RGB Color");
                imageCalculator("Max", acc[m], tintID);
                selectImage(tintID);
                close();
            }
            selectImage(frameID);
            close();
        }

        for (m = 0; m < count; m++) {
            selectImage(acc[m]);
            safeName = replace(luts[first + m], "/", "-");
            savePath = outputDir + safeName + suffix + ".png";
            saveAs("PNG", savePath);
            close();
            print("Saved: " + savePath);
        }
    }

    selectImage(srcID);
    setBatchMode("exit and display");
    print("Done. Saved " + n + " PNGs to " + outputDir);
}

// Builds the plugin's LUT dropdown list for whichever Fiji is running: the
// LUTs built into ImageJ plus every .lut file in its luts folder.
function makeLUTsArray() {
    names = newArray("Fire", "Grays", "Ice", "Spectrum", "3-3-2 RGB", "Red",
        "Green", "Blue", "Cyan", "Magenta", "Yellow", "Red/Green");
    files = getFileList(getDirectory("luts"));
    for (i = 0; i < files.length; i++) {
        if (endsWith(files[i], ".lut")) {
            name = substring(files[i], 0, lengthOf(files[i]) - 4);
            name = replace(name, "_", " ");   // the menu shows spaces
            found = false;
            for (j = 0; j < names.length; j++)
                if (names[j] == name) found = true;
            if (!found) names = Array.concat(names, name);
        }
    }
    return names;
}

# ArchaeoSight User Manual

> Complete guide to using ArchaeoSight for archaeological site analysis

---

## Table of Contents

1. [Getting Started](#1-getting-started)
2. [Running Predictions](#2-running-predictions)
3. [Site Maps](#3-site-maps)
4. [Sync & Cloud Storage](#4-sync--cloud-storage)
5. [Tips & Best Practices](#5-tips--best-practices)
6. [Troubleshooting](#6-troubleshooting)
7. [Technical Information](#7-technical-information)
8. [Support & Feedback](#8-support--feedback)

---

## 1. Getting Started

### Creating Your First Project

Projects organize your archaeological site data, including pXRF readings, site maps, and analysis results.

**Steps:**
1. Navigate to the **"Projects"** section from the main menu
2. Tap the **"+"** button to create a new project
3. Enter a descriptive project name (e.g., `Site_2025_ExcavationA`)
4. Your project is now ready to receive data

### Uploading pXRF Data

ArchaeoSight accepts CSV files from pXRF analyzers with element concentration readings.

**Steps:**
1. Open your project
2. Tap the **"+"** floating action button
3. Select your pXRF CSV file from your device
4. The app will automatically clean and normalize the data
5. **Supported elements:** Ag, Al, As, Au, Ca, Cr, Cu, Fe, K, Mg, Mn, Ni, P, Pb, Sr, Ti, V, Zn
6. Units are automatically converted to **ppm** (parts per million)

**Important Notes:**
- ✅ CSV files must have a header row with element names
- ✅ Element columns can be in any order
- ✅ Missing elements will be filled with 0.0
- ✅ Error columns (marked with `+/-`) are automatically ignored

---

## 2. Running Predictions

### Material Classification

The built-in **GBDT (Gradient Boosted Decision Trees)** model can classify materials based on elemental composition.

**Steps:**
1. Navigate to **"Model Predictions"**
2. Select your project from the dropdown
3. Choose a CSV file to analyze
4. Select prediction mode:
   - **Binary Mode**: Classifies as Soil vs. Non-soil
   - **Multiclass Mode**: Identifies specific materials (Clay, Obsidian, Bone, etc.)
5. Tap **"Run Predictions"**
6. Results show predicted class and confidence scores

### Generating Heatmaps

Visualize spatial patterns in your data with probability heatmaps.

**Steps:**
1. After running predictions, scroll to **"Heatmap Configuration"**
2. Enter GPS coordinates (optional):
   - **NW Corner Latitude/Longitude**: Reference point for your site
   - **Grid Spacing**: Distance between sample points (in meters)
3. Configure heatmap parameters:
   - **Site Width/Height**: Grid dimensions
   - **Layer**: Filter data by excavation layer
   - **N Best Points**: Number of top predictions to visualize
4. Tap **"Generate Heatmap"**
5. Use **pinch-to-zoom** and **pan** gestures to explore the heatmap

**Understanding Heatmaps:**
- **Warmer colors** (red, orange, yellow) = Higher probability
- **Cooler colors** (blue, green) = Lower probability
- Heatmaps use a propagation algorithm that spreads probability values from sample points
- The legend shows the probability scale

### Adjusting Filter Presets

Focus on specific elements relevant to your research.

**Steps:**
1. Tap the **filter icon** in the CSV viewer
2. Select or create a preset (e.g., "Core Elements": Cu, K, Ca, P)
3. Save custom presets for reuse across projects

---

## 3. Site Maps

### Adding Site Maps

Import site plans, excavation grids, or aerial imagery to overlay with your data.

**Steps:**
1. Open your project
2. Navigate to the **"Site Maps"** tab
3. Tap **"Add Site Map"**
4. Select an image file
   - **Supported formats**: JPG, PNG, WEBP, BMP, GIF
5. The map will be saved to your project folder

### Viewing Site Maps

Browse and zoom into your site imagery.

**Steps:**
1. Tap on any site map thumbnail to view full screen
2. Use **pinch-to-zoom** and **pan** gestures
3. **Swipe** to navigate between multiple site maps

> **Note:** Future updates will support map annotation and point overlays

---

## 4. Sync & Cloud Storage

### Understanding Sync

ArchaeoSight is **offline-first**: all data is stored locally on your device. Sync provides optional cloud backup via your personal GitHub repository.

**How it works:**
- When you upload files while offline, they are **queued automatically**
- Once online, files sync to your personal GitHub repo (`repo-{yourUserId}`)
- Synced files are accessible from any device where you log in

### Managing the Sync Queue

View and control which files are syncing.

**Steps:**
1. Navigate to **"Sync Queue"**
2. View all queued files waiting to upload
3. Tap the **queue icon** to see upload progress
4. Remove files from queue by tapping the **delete icon**

**Important:**
- Large CSV files may take time to upload on slow connections
- Uploads automatically pause when offline and resume when connectivity returns

### Browsing Cloud Files

Access your synced data from the cloud.

**Steps:**
1. In **"Sync Queue"**, browse your GitHub repository structure
2. Navigate folders by tapping folder names
3. Select files to download to your device
4. Create new folders with the **"+"** button

---

## 5. Tips & Best Practices

### Consistent Naming
Use descriptive project names with dates and location codes for easy identification
- Example: `Site2025_AreaB_Layer3`

### Regular Backups
Sync your data regularly, especially before major fieldwork sessions
- Prevents data loss
- Enables cross-device access

### Grid Coordinates
Maintain consistent grid coordinate systems across your excavation units for accurate heatmaps
- Use the same origin point
- Document your coordinate system

### Element Selection
Different archaeological materials have distinct elemental signatures. Experiment with filter presets to highlight relevant elements
- Copper (Cu) and Potassium (K) for hearth features
- Phosphorus (P) for organic enrichment
- Calcium (Ca) for burned bone or shell

### Layer Analysis
Analyze each stratigraphic layer separately to track temporal changes in soil composition
- Compare layers vertically
- Identify activity areas by layer

### ✅ Quality Control
Review raw CSV data before running predictions to ensure data quality
- Check for outliers
- Verify coordinate accuracy
- Ensure complete coverage

---

## 6. Troubleshooting

### ❌ CSV File Won't Upload

**Solutions:**
- ✓ Ensure the file has a `.csv` extension
- ✓ Check that the first row contains element names
- ✓ Verify the file isn't corrupted or empty
- ✓ Try opening the CSV in a text editor to check formatting

### ❌ Predictions Not Running

**Solutions:**
- ✓ Verify you've selected both a project and a CSV file
- ✓ Ensure you've chosen a prediction mode (Binary or Multiclass)
- ✓ Check that the CSV contains the required element columns
- ✓ Wait for the model to finish loading (check status message)

### ❌ Heatmap Not Generating

**Solutions:**
- ✓ Ensure predictions have been run first
- ✓ Check that your data contains X and Y coordinate columns
- ✓ Verify site dimensions are reasonable for your dataset
- ✓ Try reducing "N Best Points" if memory issues occur

### ❌ Files Not Syncing

**Solutions:**
- ✓ Check your internet connection (look for "Online" status)
- ✓ Verify you're logged in (check profile icon)
- ✓ Navigate to Sync Queue to see upload status
- ✓ Large files may take several minutes on slow connections

### ❌ App Performance Issues

**Solutions:**
- ✓ Close and restart the app
- ✓ Reduce heatmap grid size for better performance
- ✓ Archive old projects you're not actively using
- ✓ Clear device cache if storage is running low

---

## 7. Technical Information

### About the Machine Learning Model

The classification model uses **Gradient Boosted Decision Trees (GBDT)** trained on pXRF data from archaeological contexts. The model analyzes 18 element concentrations to classify materials.

**Model Capabilities:**
- Binary classification (Soil vs. Non-soil)
- Multiclass classification (Clay, Obsidian, Bone, etc.)
- Confidence scores for each prediction
- Trained on archaeological site data

### Data Privacy

All data is stored **locally on your device**. When you enable sync, data is uploaded to your **personal GitHub repository** that only you can access. ArchaeoSight does not store or access your data on external servers.

**Privacy Features:**
- Local-first storage
- Personal GitHub repository per user
- No third-party data collection
- Full data ownership

### Element Units

All element concentrations are normalized to **parts per million (ppm)**. Percentage values from pXRF output are automatically converted:

```
1% = 10,000 ppm
```

**Conversion Rules:**
- Values marked with `%` → multiply by 10,000
- Values marked with `mg/kg` or `ppm` → no conversion
- Small values (< 100) assumed to be % → multiply by 10,000
- Large values assumed to be already in ppm

### Heatmap Algorithm

Heatmaps use a **multi-source BFS (Breadth-First Search) propagation algorithm** that spreads probability values from sample points with controlled decay.

**Algorithm Parameters:**
- **Grid Size**: Resolution of the heatmap (default: 10,000 × 10,000)
- **Stamp Radius**: Area around each sample that gets full value (default: 8 grid units)
- **Neighbor Falloff**: Decay rate per step (default: 0.75 = 75% of parent value)
- **Min Propagation Cutoff**: Stops spreading when value drops below threshold

This creates smooth probability gradients that help visualize spatial patterns and identify areas of interest.

---

## 8. Support & Feedback

### Need Help?

For questions, bug reports, or feature requests, please:

- [Report Issues on GitHub](https://github.com/ArchaeoSight/ArchaeoSight/issues)
- Contact the development team
- Consult this user manual
- Visit the [GitHub Repository](https://github.com/ArchaeoSight)

### Contributing

We welcome contributions from the archaeological and developer communities! Please see our contributing guidelines on GitHub.

### Citation

If you use ArchaeoSight in your research, please cite:

```
ArchaeoSight: A Multi-Platform Application for Archaeological pXRF Data Analysis
https://github.com/ArchaeoSight
```

---

## Quick Reference

### Keyboard Shortcuts (Desktop)

| Action | Shortcut |
|--------|----------|
| Open Projects | `Ctrl/Cmd + 1` |
| Open Predictions | `Ctrl/Cmd + 2` |
| Open Sync | `Ctrl/Cmd + 3` |
| Open Help | `Ctrl/Cmd + H` |

### Supported File Formats

| Type | Formats |
|------|---------|
| Data Files | `.csv` |
| Site Maps | `.jpg`, `.jpeg`, `.png`, `.webp`, `.bmp`, `.gif` |

### Required CSV Columns

**For Predictions:**
- Element columns (at least some of): Ag, Al, As, Au, Ca, Cr, Cu, Fe, K, Mg, Mn, Ni, P, Pb, Sr, Ti, V, Zn

**For Heatmaps (in addition to elements):**
- X coordinate column (grid position)
- Y coordinate column (grid position)
- Layer column (optional, for filtering by stratigraphic layer)

---

## Appendix: Sample Workflows

### Workflow 1: Basic Site Analysis

1. Create a new project for your site
2. Upload pXRF CSV data
3. Run binary predictions to identify soil vs. non-soil
4. Generate heatmap to visualize spatial distribution
5. Export or sync results

### Workflow 2: Multi-Layer Excavation

1. Upload CSV data with layer information
2. Filter by layer in the predictions interface
3. Run predictions for each layer separately
4. Compare heatmaps across layers
5. Identify temporal changes in material distribution

### Workflow 3: Collaborative Research

1. Create project and upload initial data
2. Sync to GitHub repository
3. Team members log in on their devices
4. Download synced data
5. Add additional data files
6. All changes sync back to shared repository

---

**Version:** 1.0  
**Last Updated:** December 2025  
**Platform:** Android, iOS, Windows, macOS, Linux, Web

For the latest version of this manual, visit the [GitHub repository](https://github.com/LarryDGriffith/ArchaeoSight).


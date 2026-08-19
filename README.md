# Animal Imaging Pipeline

A MATLAB-based pipeline for processing animal MRI and CT imaging data for the localization and visualization of ECoG and DBS electrodes.

## Overview

The Animal Imaging Pipeline provides an end-to-end workflow for organizing, preprocessing, registering, and visualizing multimodal neuroimaging data from animal studies. The pipeline is designed to support reproducible research workflows and integrates widely used neuroimaging software with MATLAB-based tools.

The pipeline includes:

- DICOM-to-BIDS organization
- DICOM-to-NIfTI conversion
- Image reorientation and origin adjustment
- Within-session and cross-session image registration
- Tissue segmentation and brain mask generation
- Skull stripping
- ANTs-based nonlinear atlas registration
- Surface extraction and atlas projection
- ECoG and DBS electrode localization
- Multimodal visualization of MRI, CT, cortical surfaces, and implanted electrodes

The project is modular, allowing individual processing steps to be executed independently or combined into a complete processing workflow.

---

## Dependencies

### Required software

- MATLAB (R2023b or newer recommended)
- SPM12
- ANTs (Advanced Normalization Tools)
- dicm2nii
- BIDS-MATLAB toolbox

### MATLAB toolboxes

- Image Processing Toolbox
- Statistics and Machine Learning Toolbox

### Optional software

- MRIcroGL (visualization)
- 3D Slicer (segmentation and manual editing)
- Lead-DBS (DBS reconstruction)

Ensure all required software is installed and added to the MATLAB path before running the pipeline.

---

## Example scripts

The repository includes three example scripts demonstrating a typical workflow.

### imagingPipeline_01_process_data.m

Demonstrates the preprocessing workflow:

- Initialize the pipeline
- Organize DICOM data into a BIDS structure
- Convert DICOM to NIfTI
- Reorient images
- Perform image registration
- Segment tissues
- Generate brain masks
- Skull strip MRI
- Perform ANTs registration
- Apply atlas transforms
- Extract cortical surfaces

---

### imagingPipeline_02_electrode_localization.m

Demonstrates electrode localization procedures:

- Localize ECoG electrodes
- Perform DBS reconstruction
- Reslice MRI volumes along DBS trajectories
- Aggregate reconstructed MRI volumes
- Prepare DBS datasets for visualization

---

### imagingPipeline_03_visualization.m

Demonstrates the visualization capabilities:

- Render cortical surfaces
- Display anatomical atlases
- Visualize ECoG grids and strips
- Visualize DBS trajectories
- Generate in-plane DBS views
- Combine MRI, CT, surfaces, and electrodes into publication-quality figures

---

## Repository structure

```text
imagingPipeline.m
imagingPipeline_01_process_data.m
imagingPipeline_02_electrode_localization.m
imagingPipeline_03_visualization.m
```

Additional helper functions should be placed on the MATLAB path.

---

## Citation

If you use this pipeline in academic work, please cite the associated publication (to be added).

---

## License

Specify the appropriate repository license (e.g., MIT, BSD-3-Clause, GPL).
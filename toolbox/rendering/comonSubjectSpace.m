clear all; close all; clc;
%%
rwb = load('/Users/lampert.frederik/Documents/MATLAB/Colormaps/rwb_colormap.mat');
rgb = load('/Users/lampert.frederik/Documents/MATLAB/Colormaps/RYGyCB.mat');
load('/Users/lampert.frederik/Documents/MATLAB/Colormaps/dg_colormap.mat');
brain = load('/Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Shared_template_combined_atlas/populationTemplate_w_electrodes.mat');

%%
plot_offset = 0.05;  msize = 15;
figure('Position', [200 150 1300 800]) 
% Plot population template Brain
ctmr_surf(brain.cortex,1,cm);

%% For BP adjust locations
load('/Users/lampert.frederik/Documents/Actvities/InProgress/Canine_social_processing/data/Belka_BP_ChannelLabels.mat');
brain.subc01 = getBipolarLocs(brain.subc01,ch_names);
load('/Users/lampert.frederik/Documents/Actvities/InProgress/Canine_social_processing/data/Strelka_BP_ChannelLabels.mat');
brain.subc03 = getBipolarLocs(brain.subc03,ch_names);
load('/Users/lampert.frederik/Documents/Actvities/InProgress/Canine_social_processing/data/Mushka_BP_ChannelLabels.mat');
brain.subc05 = getBipolarLocs(brain.subc05,ch_names);
%% Add subject 01 electrodes
th=100; phi=40;
FL_label_add_popout(brain.subc01,[], plot_offset, th, phi, msize)
hold on

%% Plot subject 03 electrodes
% Switch x positions to plot everything on the right side
plot_offset = 0.08;
subc03 = brain.subc03;
subc03(:,1) = subc03(:,1)*(-1);
FL_label_add_popout(subc03,[], plot_offset, th, phi, msize)
hold on

%% Add subject 05 electrodes
plot_offset = 0.05;  msize = 15;
FL_label_add_popout(brain.subc05,[], plot_offset, th, phi, msize)
hold on
set(gcf,'color','w');
loc_view(100,40);
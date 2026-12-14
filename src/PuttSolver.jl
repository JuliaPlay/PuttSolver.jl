module PuttSolver

using ForwardDiff
using LinearAlgebra
using Makie
using OrdinaryDiffEqTsit5: ODEProblem, Tsit5, solve
using Random

export explore, demo, build_explorer, random_green, putt, find_putt, holed

include("theme.jl")
include("physics.jl")
include("window.jl")

end

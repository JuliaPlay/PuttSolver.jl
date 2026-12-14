using Test
using CairoMakie
using ForwardDiff
using LinearAlgebra
using PuttSolver

const PS = PuttSolver

@testset "PuttSolver" begin
    @testset "Roll and capture" begin
        flat = PS.Green(0, 0, PS.Bump[], 0)
        mu, speed = 0.065, 2.4
        traj = putt(flat, (0.0, 0.0), 0.0, speed; mu)
        distance = speed^2 / (2mu * PS.GRAVITY)
        x, y, vx, vy = traj.u[end]
        @test x ≈ distance rtol=0.05
        @test y ≈ 0
        @test hypot(vx, vy) < 0.001
        @test traj.t ≈ collect(0:0.02:15)
        @test holed(traj, (distance, 0))
        @test !holed(traj, (1.0, 0.0))
        @test !holed(traj, (distance, 0.06))
        segment(speed) = (; u=[[0.0, 0, speed, 0], [0.14, 0, speed, 0]], t=[0.0,0.1])
        @test holed(segment(1.4), (0.07, 0.0))
        @test !holed(segment(1.6), (0.07, 0.0))
    end

    @testset "Height and endpoint derivatives" begin
        g = random_green(; seed=28)
        @test hypot(g.tilt_x, g.tilt_y) <= 0.01 + eps(0.01)
        bare = random_green(; seed=28, hills=0)
        p = [4.3, 6.1]
        @test PS.elevation(bare, p...) ≈ g.tilt_x*p[1] + g.tilt_y*p[2]
        @test collect(PS.gradient(g, p...)) ≈ ForwardDiff.gradient(p -> PS.elevation(g, p...), p)
        @test PS.elevation(g, p...) == PS.elevation(random_green(; seed=28), p...)
        start, q = (2.0, 1.0), [0.4, 3.1]
        endpoint(q) = putt(g, start, q...; mu=0.075).u[end][1:2]
        jac = ForwardDiff.jacobian(endpoint, q)
        h = 1e-4
        for (i, delta) in enumerate(([h, 0], [0, h]))
            finite = (endpoint(q + delta) - endpoint(q - delta))/(2h)
            @test jac[:, i] ≈ finite rtol=1e-3 atol=5e-4
        end
    end

    @testset "Find the putt" begin
        for seed in (PS.DEMO_SEED, 3, 27, 46)
            g = random_green(; seed)
            attempts = find_putt(g, PS.TEE, PS.CUP)
            @test 1 <= length(attempts) <= 25
            @test last(attempts).holed
            @test holed(last(attempts).trajectory, PS.CUP)
            @test last(attempts).miss_distance ≈ norm(last(attempts).trajectory.u[end][1:2] .- PS.CUP)
            if seed == PS.DEMO_SEED
                @test 4 <= length(attempts) <= 10
                @test first(attempts).miss_distance > 2
                @test !first(attempts).holed
                @test length(find_putt(g, PS.TEE, PS.CUP; maxiter=1)) == 1
                @test only(find_putt(g, PS.TEE, PS.TEE)).holed
            end
        end
    end

    @testset "Explorer" begin
        CairoMakie.activate!(; px_per_unit=1)
        fig, s = build_explorer(; size=(960,576))
        Makie.update_state_before_display!(fig)
        @test s.mode[] == :ball
        function click_green(p)
            scene = s.ax.scene
            pixel = Makie.project(scene, Point2f(p)) + Makie.viewport(scene)[].origin
            events(fig).mouseposition[] = Tuple(pixel)
            for action in (Mouse.press, Mouse.release)
                events(fig).mousebutton[] = Makie.MouseButtonEvent(Mouse.left, action)
            end
        end
        click_green((3, 2))
        @test s.start[] ≈ Point2f(3, 2)
        s.controls.hole.clicks[] += 1
        @test s.mode[] == :hole
        click_green((13, 7))
        @test s.hole[] ≈ Point2f(13, 7)
        s.controls.ball.clicks[] += 1
        @test s.mode[] == :ball
        s.controls.find.clicks[] += 1
        @test !isempty(s.strokes)
        @test s.strokes[end].holed
        @test PS.advance!(s)
        @test PS.advance!(s)
        @test s.ball[] != s.start[]
        while PS.advance!(s)
        end
        @test startswith(s.status[], "holed on attempt")
        @test s.ball[] == s.hole[]
        @test s.ballsize[] == 0
        mktempdir() do dir
            path = joinpath(dir, "putt.png")
            save(path, fig; px_per_unit=1)
            @test filesize(path) > 1000
        end
        set_close_to!(s.controls.speed, 0.08)
        @test isempty(s.strokes)
        @test s.ball[] == s.start[]
        set_close_to!(s.controls.hills, 1.4)
        @test s.green[].hills ≈ 1.4
        previous = s.seed[]
        s.controls.new_green.clicks[] += 1
        @test s.seed[] != previous
        @test s.green[].hills ≈ 1.4
    end
end
